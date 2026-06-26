# =====================================================================
#  install_course_custom_nodes.ps1
#  comfy_course_manifest.json 기준으로 custom_nodes 에 강의 버전을 설치한다.
#    - git 노드     : git clone + 지정 commit checkout
#    - registry 노드: 해당 버전 node.zip 다운로드 + 압축 해제 (동일 버전)
#  * 기존 폴더는 삭제하지 않고 backup 으로 이동한다.
# =====================================================================
[CmdletBinding()]
param(
    [string]$ComfyRoot = "",
    [switch]$NonInteractive,
    [ValidateSet("1","2")]
    [string]$Mode = "1"
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
try { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 } catch {}

$ScriptDir = $PSScriptRoot
$ToolRoot  = Split-Path -Parent $ScriptDir
$LogDir    = Join-Path $ToolRoot "logs"
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$Stamp        = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile      = Join-Path $LogDir ("install_{0}.log" -f $Stamp)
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
        (Join-Path $env:USERPROFILE "StabilityMatrix\Packages\ComfyUI"),
        (Join-Path $env:USERPROFILE "Documents\StabilityMatrix\Data\Packages\ComfyUI"),
        (Join-Path $env:USERPROFILE "Documents\StabilityMatrix\Packages\ComfyUI"))
    $candidates = @($candidates | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath (Join-Path $c "custom_nodes"))) {
            Write-Host ("ComfyUI 경로를 찾았습니다: {0}" -f $c) -ForegroundColor Green
            if ($NonInteractive) { return $c }
            if ((Read-Host "이 경로를 사용할까요? (Y = 사용 / N = 직접입력)") -match '^(y|Y|)$') { return $c }
        }
    }
    if ($NonInteractive) {
        Write-Log "ComfyUI 경로를 찾지 못했습니다." "Red"
        Write-Log "먼저 Stability Matrix를 실행하고 Package 화면에서 ComfyUI 0.17.0을 설치하세요." "Yellow"
        Write-Log "포터블 구조라면 보통 SM\Data\Packages\ComfyUI 또는 ComfyUI2 폴더에 설치됩니다." "Yellow"
        Write-Log "설치 후 이 도구로 돌아와서 1번을 다시 실행하면 됩니다." "Yellow"
        Write-Log ("찾으려던 기본 경로: {0}" -f $Initial) "Gray"
        return $null
    }
    while ($true) {
        $p = (Read-Host "ComfyUI 루트 경로를 입력하세요 (예: D:\SM\Data\Packages\ComfyUI 또는 D:\SM\Packages\ComfyUI)").Trim('"').Trim()
        if (Test-Path -LiteralPath (Join-Path $p "custom_nodes")) { return $p }
        Write-Host "  -> custom_nodes 폴더가 없습니다. 다시 입력하세요." -ForegroundColor Yellow
    }
}
function Find-Python { param([string]$Root)
    foreach ($c in @((Join-Path $Root "venv\Scripts\python.exe"),(Join-Path $Root ".venv\Scripts\python.exe"),(Join-Path $Root "python_embeded\python.exe"))) {
        if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    }
    return $null
}
function Backup-Folder { param([string]$Src,[string]$BackupDir)
    if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
    Move-Item -LiteralPath $Src -Destination (Join-Path $BackupDir (Split-Path -Leaf $Src)) -Force
}
function Install-GitNode { param($Node,[string]$Dest)
    & git clone --quiet "$($Node.remote)" "$Dest" 2>$null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $Dest)) { return "git clone 실패" }
    if ($Node.commit) {
        & git -C "$Dest" checkout -q "$($Node.commit)" 2>$null
        if ($LASTEXITCODE -ne 0) { return "checkout 실패(commit=$($Node.commit))" }
    }
    return $null
}
function Set-ComfyVersion { param($Manifest,[string]$Root,[bool]$HasGit)
    if (-not $Manifest.comfyui -or [string]::IsNullOrWhiteSpace($Manifest.comfyui.commit)) { return }
    $expected = [string]$Manifest.comfyui.commit
    $gitDir = Join-Path $Root ".git"
    if (-not (Test-Path -LiteralPath $gitDir)) {
        Write-Log "ComfyUI 폴더가 git 저장소가 아니어서 본체 버전 고정은 건너뜁니다." "Yellow"
        return
    }
    if (-not $HasGit) {
        Write-Log "Git이 없어 ComfyUI 본체 버전 고정을 건너뜁니다." "Yellow"
        return
    }
    Write-Log ("ComfyUI 본체를 강의 commit으로 맞춥니다: {0}" -f $expected.Substring(0,8)) "Cyan"
    & git -C "$Root" fetch --quiet origin 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Log "  git fetch 실패 - 로컬에 commit이 있으면 checkout만 시도합니다." "Yellow" }
    & git -C "$Root" checkout -q "$expected" 2>$null
    if ($LASTEXITCODE -ne 0) { Write-Log "  ComfyUI checkout 실패. Stability Matrix에서 ComfyUI 설치 후 다시 실행하세요." "Red"; return }
    Write-Log "  ComfyUI 본체 버전 고정 완료" "Green"
}
function Install-RegistryNode { param($Node,[string]$Dest)
    if ([string]::IsNullOrWhiteSpace($Node.download_url)) { return "다운로드 주소가 없어요 (도구를 다시 받아 주세요)" }
    $tmp = Join-Path $env:TEMP ("courseenv_{0}.zip" -f ([guid]::NewGuid().ToString('N')))
    try {
        Invoke-WebRequest -Uri $Node.download_url -OutFile $tmp -TimeoutSec 300 -UseBasicParsing
    } catch { return ("다운로드 실패: {0}" -f $_.Exception.Message) }
    if (-not (Test-Path -LiteralPath $tmp)) { return "다운로드 파일 없음" }
    try {
        New-Item -ItemType Directory -Path $Dest -Force | Out-Null
        Expand-Archive -LiteralPath $tmp -DestinationPath $Dest -Force
        try {
            $rel = Get-ChildItem -LiteralPath $Dest -Recurse -File | ForEach-Object { $_.FullName.Substring($Dest.Length).TrimStart('\').Replace('\','/') } | Where-Object { $_ -ne '.tracking' } | Sort-Object
            [System.IO.File]::WriteAllText((Join-Path $Dest '.tracking'), ($rel -join "`n"), (New-Object System.Text.UTF8Encoding($false)))
        } catch {}
    } catch { return ("압축 해제 실패: {0}" -f $_.Exception.Message) }
    finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    return $null
}

# =====================================================================
Write-Log "==== 강의용 Custom Node 설치 시작 ====" "Cyan"
if (-not (Test-Path -LiteralPath $ManifestPath)) { Write-Log "설치 정보 파일(comfy_course_manifest.json)을 찾을 수 없어요. 도구 폴더가 온전한지 확인하세요." "Red"; if (-not $NonInteractive) { Read-Host "엔터를 누르면 종료합니다" }; exit 1 }
$hasGit = [bool](Get-Command git -ErrorAction SilentlyContinue)

Write-Host ""
Write-Host "  [주의] 설치 전에 ComfyUI 와 Stability Matrix 를 모두 종료해 주세요." -ForegroundColor Yellow
if (-not $NonInteractive) { Read-Host "  종료했으면 엔터를 누르세요" | Out-Null }

$ComfyRoot = Read-ComfyRoot -Initial $ComfyRoot
if ([string]::IsNullOrWhiteSpace($ComfyRoot)) {
    if (-not $NonInteractive) { Read-Host "엔터를 누르면 종료합니다" | Out-Null }
    exit 1
}
$CustomNodesDir = Join-Path $ComfyRoot "custom_nodes"
if (-not (Test-Path -LiteralPath $CustomNodesDir)) { New-Item -ItemType Directory -Path $CustomNodesDir -Force | Out-Null }
Write-Log ("ComfyUI 루트: {0}" -f $ComfyRoot) "Green"

$Python = Find-Python -Root $ComfyRoot
if (-not $Python) {
    if ($NonInteractive) {
        $Python=$null
        Write-Log "Python 미검출 - requirements 자동설치 생략" "Yellow"
    } else {
        $Python=(Read-Host "python.exe 경로(requirements용, 모르면 Enter)").Trim('"').Trim(); if ([string]::IsNullOrWhiteSpace($Python) -or -not (Test-Path -LiteralPath $Python)){ $Python=$null; Write-Log "Python 미검출 - requirements 자동설치 생략" "Yellow" }
    }
}

$manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
Set-ComfyVersion -Manifest $manifest -Root $ComfyRoot -HasGit $hasGit
$courseNodes = @($manifest.custom_nodes)
$nonGit = @($manifest.non_git_nodes)
Write-Log ("강의에서 사용한 노드 {0}개를 설치합니다." -f $courseNodes.Count) "Green"

if (-not $hasGit -and (@($courseNodes | Where-Object { $_.source -eq 'git' }).Count -gt 0)) {
    Write-Log "이 중 일부는 Git 프로그램이 필요해요. 없으면 https://git-scm.com/download/win 에서 설치하세요." "Yellow"
}

if ($NonInteractive) {
    $mode = $Mode
    Write-Log "자동 설치 모드: 기존 노드는 유지하고, 강의에 필요한 노드만 버전 고정합니다." "Cyan"
} else {
    Write-Host ""
    Write-Host "  설치 방식을 골라주세요 (숫자 입력 후 Enter)" -ForegroundColor Cyan
    Write-Host "   [1] 기존 노드는 유지하고, 강의에 필요한 노드만 버전 고정"
    Write-Host "   [2] 기존 노드를 전부 백업하고, 강의용 노드만 새로 설치"
    $mode = (Read-Host "번호 입력 (1 또는 2 / Enter = 1)").Trim()
}
if ($mode -ne "2") { $mode = "1" }
$BackupDir = Join-Path $ComfyRoot ("custom_nodes_backup_{0}" -f $Stamp)

if ($mode -eq "2") {
    Write-Log "[클린 모드] 기존 custom_nodes 폴더 백업 이동" "Yellow"
    Get-ChildItem -LiteralPath $CustomNodesDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Name -eq "__pycache__") { return }
        try { Backup-Folder -Src $_.FullName -BackupDir $BackupDir; Write-Log ("  백업: {0}" -f $_.Name) "Gray" }
        catch { Write-Log ("  백업 실패: {0} ({1})" -f $_.Name,$_.Exception.Message) "Red" }
    }
}


$failed = New-Object System.Collections.ArrayList
$okCount = 0
$idx = 0
$total = $courseNodes.Count
foreach ($node in $courseNodes) {
    $name = $node.folder_name
    if ([string]::IsNullOrWhiteSpace($name)) { continue }
    $idx++
    Write-Log ("[{0}/{1}] {2}" -f $idx, $total, $name) "Cyan"
    $dest = Join-Path $CustomNodesDir $name

    if ($mode -eq "1" -and (Test-Path -LiteralPath $dest)) {
        try { Backup-Folder -Src $dest -BackupDir $BackupDir; Write-Log "  기존 폴더 백업 이동" "Gray" }
        catch { Write-Log ("  기존 폴더 백업 실패 - 건너뜀: {0}" -f $_.Exception.Message) "Red"; [void]$failed.Add(@{name=$name;reason="backup failed"}); continue }
    }

    $err = $null
    if ($node.source -eq "git") {
        if (-not $hasGit) { $err = "git 미설치" } else { $err = Install-GitNode -Node $node -Dest $dest }
    } elseif ($node.source -eq "registry") {
        Write-Log ("  강의 버전({0}) 받는 중..." -f $node.version) "Gray"
        $err = Install-RegistryNode -Node $node -Dest $dest
    } else { $err = ("설치 방법을 알 수 없어요: {0}" -f $node.source) }

    if ($err) { Write-Log ("  실패: {0}" -f $err) "Red"; [void]$failed.Add(@{name=$name;reason=$err}); continue }
    Write-Log "  완료" "Green"

    $reqPath = Join-Path $dest "requirements.txt"
    if ((Test-Path -LiteralPath $reqPath) -and $Python) {
        Write-Log "  pip install -r requirements.txt ..." "Gray"
        try {
            & "$Python" -m pip install -r "$reqPath" 2>&1 | Add-Content -LiteralPath $LogFile -Encoding UTF8
            if ($LASTEXITCODE -ne 0) { Write-Log "  requirements 설치 경고/실패(로그확인)" "Yellow"; [void]$failed.Add(@{name=$name;reason="pip install failed"}) }
            else { Write-Log "  requirements 완료" "Green" }
        } catch { Write-Log ("  requirements 예외: {0}" -f $_.Exception.Message) "Yellow"; [void]$failed.Add(@{name=$name;reason="pip exception"}) }
    } elseif ((Test-Path -LiteralPath $reqPath) -and -not $Python) {
        Write-Log "  requirements.txt 있으나 Python 미검출 - 수동 설치 필요" "Yellow"
    }

    $instPath = Join-Path $dest "install.py"
    if (Test-Path -LiteralPath $instPath) {
        if (-not (Test-Path -LiteralPath $reqPath) -and $Python) {
            Write-Log "  추가 의존성 설치 실행..." "Gray"
            try { & "$Python" "$instPath" 2>&1 | Add-Content -LiteralPath $LogFile -Encoding UTF8 } catch { Write-Log ("  추가 설치 경고: {0}" -f $_.Exception.Message) "Yellow" }
        } else {
            Add-Content -LiteralPath $LogFile -Value "        (참고) install.py 있음 - requirements.txt 로 의존성이 설치되므로 자동 실행 생략." -Encoding UTF8
        }

    }
    $okCount++
}

if ($nonGit.Count -gt 0) {
    Write-Log "다음은 자동 설치 대상이 아닙니다(수동 확인):" "Yellow"
    foreach ($n in $nonGit) { Write-Log ("  - {0} ({1})" -f $n.folder_name,$n.reason) "Yellow" }
}
Write-Log "==================================================" "Cyan"
Write-Log ("설치 완료 — 성공 {0}개 / 실패 {1}개" -f $okCount,$failed.Count) ($(if($failed.Count){"Yellow"}else{"Green"}))
foreach ($f in $failed) { Write-Log ("  - {0} : {1}" -f $f.name,$f.reason) "Yellow" }
if (Test-Path -LiteralPath $BackupDir) { Write-Log ("기존 노드 백업: {0}" -f $BackupDir) "Gray" }
Write-Host ""
Write-Host "  설치 완료. '2_설치상태_확인하기.bat' 으로 검증하세요." -ForegroundColor Cyan
if (-not $NonInteractive) { Read-Host "엔터를 누르면 종료합니다" }
