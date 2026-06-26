# =====================================================================
#  verify_course_env.ps1
#  설치된 Custom Node 가 manifest 의 버전(commit / registry version)과
#  일치하는지 검증한다.
# =====================================================================
[CmdletBinding()]
param(
    [string]$ComfyRoot = "",
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$ScriptDir = $PSScriptRoot
$ToolRoot  = Split-Path -Parent $ScriptDir
$LogDir    = Join-Path $ToolRoot "logs"
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$Stamp        = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile      = Join-Path $LogDir ("verify_{0}.log" -f $Stamp)
$ManifestPath = Join-Path $ToolRoot "comfy_course_manifest.json"

function Write-Log { param([string]$Message,[string]$Color="Gray")
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message
    Write-Host $line -ForegroundColor $Color
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}
function Get-SmComfyCandidates {
    $candidates = New-Object System.Collections.Generic.List[string]
    $drives = [System.IO.DriveInfo]::GetDrives() |
        Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed -and $_.IsReady }
    foreach ($drive in $drives) {
        $smRoot = Join-Path $drive.Name "SM"
        foreach ($packageRoot in @((Join-Path $smRoot "Data\Packages"), (Join-Path $smRoot "Packages"))) {
            $candidates.Add((Join-Path $packageRoot "ComfyUI"))
            if (Test-Path -LiteralPath $packageRoot) {
                Get-ChildItem -LiteralPath $packageRoot -Directory -Filter "ComfyUI*" -ErrorAction SilentlyContinue |
                    ForEach-Object { $candidates.Add($_.FullName) }
            }
        }
    }
    return @($candidates)
}
function Read-ComfyRoot { param([string]$Initial)
    $candidates = @($Initial) + (Get-SmComfyCandidates) + @(
        (Join-Path $env:APPDATA "StabilityMatrix\Data\Packages\ComfyUI"),
        (Join-Path $env:APPDATA "StabilityMatrix\Packages\ComfyUI"),
        (Join-Path $env:USERPROFILE "StabilityMatrix\Data\Packages\ComfyUI"),
        (Join-Path $env:USERPROFILE "StabilityMatrix\Packages\ComfyUI"))
    $candidates = @($candidates | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath (Join-Path $c "custom_nodes"))) {
            Write-Host ("ComfyUI 경로를 찾았습니다: {0}" -f $c) -ForegroundColor Green
            if ($NonInteractive) { return $c }
            if ((Read-Host "이 경로를 사용할까요? (Y = 사용 / N = 직접입력)") -match '^(y|Y|)$') { return $c }
        }
    }
    if ($NonInteractive) {
        throw "ComfyUI 경로를 자동으로 찾지 못했습니다. Stability Matrix에서 ComfyUI 0.17.0을 먼저 설치하세요."
    }
    while ($true) {
        $p = (Read-Host "ComfyUI 루트 경로를 입력하세요").Trim('"').Trim()
        if (Test-Path -LiteralPath (Join-Path $p "custom_nodes")) { return $p }
        Write-Host "  -> custom_nodes 폴더가 없습니다. 다시 입력하세요." -ForegroundColor Yellow
    }
}
function Get-GitValue { param([string]$RepoPath,[string[]]$GitArgs)
    try { $out = & git -C "$RepoPath" @GitArgs 2>$null; if ($LASTEXITCODE -eq 0 -and $null -ne $out){ return (($out|Out-String).Trim()) } } catch {}
    return $null
}
function Get-PyprojectVersion { param([string]$Path)
    $pp = Join-Path $Path "pyproject.toml"
    if (-not (Test-Path -LiteralPath $pp)) { return $null }
    $t = Get-Content -LiteralPath $pp -Raw -ErrorAction SilentlyContinue
    if ($t -match '(?m)^\s*version\s*=\s*"([^"]+)"') { return $Matches[1] }
    return $null
}

# =====================================================================
Write-Log "==== 강의 환경 검증 시작 ====" "Cyan"
if (-not (Test-Path -LiteralPath $ManifestPath)) { Write-Log "설치 정보 파일(comfy_course_manifest.json)을 찾을 수 없어요. 도구 폴더가 온전한지 확인하세요." "Red"; if (-not $NonInteractive) { Read-Host "엔터를 누르면 종료합니다" }; exit 1 }
$hasGit = [bool](Get-Command git -ErrorAction SilentlyContinue)

$ComfyRoot = Read-ComfyRoot -Initial $ComfyRoot
$CustomNodesDir = Join-Path $ComfyRoot "custom_nodes"
$manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$courseNodes = @($manifest.custom_nodes)

$cOK=0; $cMiss=0; $cMis=0; $cNotGit=0; $cFail=0
$manual = New-Object System.Collections.ArrayList
Write-Log ("검증 대상: {0} 개" -f $courseNodes.Count) "Gray"
Write-Log "--------------------------------------------------" "Gray"

foreach ($node in $courseNodes) {
    $name = $node.folder_name
    $dest = Join-Path $CustomNodesDir $name
    if (-not (Test-Path -LiteralPath $dest)) { Write-Log ("  [MISSING ] {0}" -f $name) "Red"; $cMiss++; continue }

    if ($node.source -eq "git") {
        if (-not (Test-Path -LiteralPath (Join-Path $dest ".git"))) { Write-Log ("  [NOT_GIT ] {0} (수동 확인)" -f $name) "Yellow"; $cNotGit++; [void]$manual.Add($name); continue }
        if (-not $hasGit) { Write-Log ("  [SKIP    ] {0} (git 미설치)" -f $name) "Yellow"; $cFail++; continue }
        $cur = Get-GitValue $dest @("rev-parse","HEAD")
        if (-not $cur) { Write-Log ("  [FAILED  ] {0} (commit 조회 실패)" -f $name) "Yellow"; $cFail++; continue }
        if ($node.commit -and ($cur -eq $node.commit)) { Write-Log ("  [OK      ] {0}  @ {1}" -f $name,$cur.Substring(0,8)) "Green"; $cOK++ }
        else { Write-Log ("  [MISMATCH] {0}" -f $name) "Yellow"
               Write-Log ("              현재 {0} / 기대 {1}" -f $cur.Substring(0,8), ($(if($node.commit){$node.commit.Substring(0,8)}else{'?'}))) "Yellow"; $cMis++ }
    }
    elseif ($node.source -eq "registry") {
        $cur = Get-PyprojectVersion $dest
        if (-not $cur) { Write-Log ("  [FAILED  ] {0} (버전 조회 실패 - pyproject 없음)" -f $name) "Yellow"; $cFail++; continue }
        if ("$cur" -eq "$($node.version)") {
            Write-Log ("  [OK      ] {0}  v{1}" -f $name,$cur) "Green"; $cOK++
            if ($node.requirements -eq $true) { Write-Log "              ! requirements.txt 있음 - import 오류 시 pip install 필요" "DarkYellow" }
        } else { Write-Log ("  [MISMATCH] {0}  현재 v{1} / 기대 v{2}" -f $name,$cur,$node.version) "Yellow"; $cMis++ }
    }
    else { Write-Log ("  [FAILED  ] {0} (source 불명)" -f $name) "Yellow"; $cFail++ }
}

Write-Log "==================================================" "Cyan"
Write-Log "검증 요약" "Cyan"
Write-Log ("  OK       : {0}" -f $cOK) "Green"
Write-Log ("  MISSING  : {0}" -f $cMiss) ($(if($cMiss){"Red"}else{"Gray"}))
Write-Log ("  MISMATCH : {0}" -f $cMis) ($(if($cMis){"Yellow"}else{"Gray"}))
Write-Log ("  NOT_GIT  : {0}" -f $cNotGit) ($(if($cNotGit){"Yellow"}else{"Gray"}))
Write-Log ("  FAILED   : {0}" -f $cFail) ($(if($cFail){"Yellow"}else{"Gray"}))
if ($manual.Count -gt 0) { Write-Log ("  수동 확인: {0}" -f ($manual -join ", ")) "Yellow" }
if ($cMiss -eq 0 -and $cMis -eq 0 -and $cFail -eq 0) { Write-Log "==> 모든 강의용 노드가 일치합니다. 강의와 동일한 환경입니다." "Green" }
else { Write-Log "==> 일부 노드가 일치하지 않습니다. 위 항목을 확인하거나 설치를 다시 실행하세요." "Yellow" }
if (-not $NonInteractive) { Read-Host "엔터를 누르면 종료합니다" }
