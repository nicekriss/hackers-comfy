# =====================================================================
#  install_stability_matrix.ps1
#  Downloads the official Stability Matrix release used for the course.
# =====================================================================
[CmdletBinding()]
param(
    [string]$InstallDir = "",
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
try { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 } catch {}

$ScriptDir = $PSScriptRoot
$ToolRoot  = Split-Path -Parent $ScriptDir
$LogDir    = Join-Path $ToolRoot "logs"
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$Stamp        = Get-Date -Format "yyyyMMdd_HHmmss"
$LogFile      = Join-Path $LogDir ("stability_matrix_{0}.log" -f $Stamp)
$ManifestPath = Join-Path $ToolRoot "comfy_course_manifest.json"

function Write-Log { param([string]$Message,[string]$Color="Gray")
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message
    Write-Host $line -ForegroundColor $Color
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}
function Download-FileWithProgress {
    param(
        [string]$Uri,
        [string]$OutFile
    )

    $request = [System.Net.HttpWebRequest]::Create($Uri)
    $request.UserAgent = "ComfyUI-Course-Environment-Tool"
    $request.Timeout = 900000
    $request.ReadWriteTimeout = 900000

    $response = $null
    $inputStream = $null
    $outputStream = $null
    try {
        $response = $request.GetResponse()
        $totalBytes = [int64]$response.ContentLength
        $inputStream = $response.GetResponseStream()
        $outputStream = [System.IO.File]::Open($OutFile, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $buffer = New-Object byte[] 1048576
        $downloaded = [int64]0
        $lastReport = Get-Date

        while (($read = $inputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $outputStream.Write($buffer, 0, $read)
            $downloaded += $read
            $now = Get-Date
            if (($now - $lastReport).TotalSeconds -ge 2) {
                if ($totalBytes -gt 0) {
                    $percent = [Math]::Round(($downloaded / $totalBytes) * 100, 1)
                    $doneMb = [Math]::Round($downloaded / 1MB, 1)
                    $totalMb = [Math]::Round($totalBytes / 1MB, 1)
                    Write-Log ("Downloading... {0}% ({1} MB / {2} MB)" -f $percent, $doneMb, $totalMb) "Cyan"
                } else {
                    $doneMb = [Math]::Round($downloaded / 1MB, 1)
                    Write-Log ("Downloading... {0} MB" -f $doneMb) "Cyan"
                }
                $lastReport = $now
            }
        }

        if ($totalBytes -gt 0) {
            Write-Log ("Download complete. 100% ({0} MB)" -f ([Math]::Round($totalBytes / 1MB, 1))) "Green"
        } else {
            Write-Log "Download complete." "Green"
        }
    } finally {
        if ($outputStream) { $outputStream.Dispose() }
        if ($inputStream) { $inputStream.Dispose() }
        if ($response) { $response.Dispose() }
    }
}
function Get-FixedDrives {
    $drives = [System.IO.DriveInfo]::GetDrives() |
        Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed -and $_.IsReady } |
        ForEach-Object { $_.Name.Substring(0, 2).ToUpperInvariant() }
    if (-not $drives -or $drives.Count -eq 0) { $drives = @($env:SystemDrive.ToUpperInvariant()) }
    return @($drives | Select-Object -Unique)
}
function Convert-ToSmInstallDir { param([string]$Value)
    $v = $Value.Trim('"').Trim()
    if ($v -match '^[A-Za-z]:?$') {
        return ("{0}:\SM" -f $v.Substring(0, 1).ToUpperInvariant())
    }
    return $v
}
function Get-DefaultInstallDir { param($StabilityMatrixInfo)
    $preferred = if ($StabilityMatrixInfo.default_install_dir) { [string]$StabilityMatrixInfo.default_install_dir } else { "D:\SM" }
    $drive = Split-Path -Qualifier $preferred
    if (-not [string]::IsNullOrWhiteSpace($drive) -and (Test-Path -LiteralPath ($drive + "\"))) {
        return $preferred
    }
    $fixedDrives = Get-FixedDrives
    $fallbackDrive = if ($fixedDrives -contains $env:SystemDrive.ToUpperInvariant()) { $env:SystemDrive.ToUpperInvariant() } else { $fixedDrives[0] }
    return ("{0}\SM" -f $fallbackDrive.TrimEnd('\'))
}

Write-Log "==== Stability Matrix course version setup ====" "Cyan"
if (-not (Test-Path -LiteralPath $ManifestPath)) {
    Write-Log "Could not find comfy_course_manifest.json. Check that the tool folder is complete." "Red"
    if (-not $NonInteractive) { Read-Host "Press Enter to exit" }
    exit 1
}

$manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$sm = $manifest.stability_matrix
if (-not $sm -or [string]::IsNullOrWhiteSpace($sm.download_url)) {
    Write-Log "Stability Matrix download info is missing from the manifest." "Red"
    if (-not $NonInteractive) { Read-Host "Press Enter to exit" }
    exit 1
}

Write-Host ""
Write-Host ("  Course Stability Matrix version: {0}" -f $sm.version) -ForegroundColor Green
Write-Host ("  Selected for: {0}" -f $sm.selected_for) -ForegroundColor DarkGray
Write-Host "  설치 위치: 선택한 로컬 드라이브의 \SM 폴더  (예: D:\SM, C:\SM)" -ForegroundColor DarkGray
Write-Host ""

if ([string]::IsNullOrWhiteSpace($InstallDir)) {
    $default = Get-DefaultInstallDir -StabilityMatrixInfo $sm
    if ($NonInteractive) {
        $InstallDir = $default
    } else {
        $typed = (Read-Host ("Install drive or folder (press Enter for {0}, example: D or D:\SM)" -f $default)).Trim('"').Trim()
        if ([string]::IsNullOrWhiteSpace($typed)) { $InstallDir = $default } else { $InstallDir = Convert-ToSmInstallDir $typed }
    }
}

$InstallDir = Convert-ToSmInstallDir $InstallDir
$safeFileName = [System.IO.Path]::GetFileNameWithoutExtension([string]$sm.file)
$safeExtension = [System.IO.Path]::GetExtension([string]$sm.file)
$zipPath = Join-Path $env:TEMP ("{0}_{1}_{2}{3}" -f $safeFileName, $PID, $Stamp, $safeExtension)
$exePath = Join-Path $InstallDir "StabilityMatrix.exe"

if (Test-Path -LiteralPath $exePath) {
    Write-Log ("Stability Matrix already exists: {0}" -f $exePath) "Yellow"
    if ($NonInteractive) {
        Write-Log "Already installed. Skipping download in launcher mode." "Yellow"
        exit 0
    }
    $answer = (Read-Host "Download the course version again? (Y = yes / N = skip)").Trim()
    if ($answer -notmatch '^(y|Y)$') {
        Write-Log "Skipped by user choice." "Yellow"
        Read-Host "Press Enter to exit"
        exit 0
    }
    $backup = "{0}_backup_{1}" -f $InstallDir, $Stamp
    Write-Log ("Backing up existing folder: {0}" -f $backup) "Gray"
    Move-Item -LiteralPath $InstallDir -Destination $backup -Force
}

if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }

Write-Log ("Downloading from official GitHub release: {0}" -f $sm.file) "Cyan"
try {
    Download-FileWithProgress -Uri $sm.download_url -OutFile $zipPath
} catch {
    Write-Log ("Download failed: {0}" -f $_.Exception.Message) "Red"
    if (-not $NonInteractive) { Read-Host "Press Enter to exit" }
    exit 1
}

Write-Log "Extracting archive..." "Cyan"
try {
    Expand-Archive -LiteralPath $zipPath -DestinationPath $InstallDir -Force
} catch {
    Write-Log ("Extract failed: {0}" -f $_.Exception.Message) "Red"
    if (-not $NonInteractive) { Read-Host "Press Enter to exit" }
    exit 1
} finally {
    Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
}

if (Test-Path -LiteralPath $exePath) {
    Write-Log ("Setup complete: {0}" -f $exePath) "Green"
    Write-Host ""
    Write-Host "  Next steps" -ForegroundColor Cyan
    Write-Host "   1. Run StabilityMatrix.exe."
    Write-Host ("   2. Install folder: {0}" -f $InstallDir)
    Write-Host "   3. Install ComfyUI in Stability Matrix."
    Write-Host "   4. Run 1_course_environment_install.bat / 1_강의환경_설치하기.bat."
} else {
    Write-Log "Archive extracted, but StabilityMatrix.exe was not found. Check the install folder." "Yellow"
}

if (-not $NonInteractive) { Read-Host "Press Enter to exit" }
