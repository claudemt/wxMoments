param([switch]$Install)

$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectDir
$RuntimeDir = Join-Path $ProjectDir 'runtime'
$VenvDir = Join-Path $RuntimeDir '.venv'
$PythonExe = Join-Path $VenvDir 'Scripts\python.exe'
$Requirements = Join-Path $ProjectDir 'requirements.txt'
$OptionalRequirements = Join-Path $ProjectDir 'config\requirements-optional.txt'
$InstallLog = Join-Path $RuntimeDir 'install.log'
$Stamp = Join-Path $RuntimeDir '.installed'
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'
$env:WXMOMENTS_RUNTIME_DIR = $RuntimeDir
$env:WECHAT_TOOL_DATA_DIR = $RuntimeDir
$env:WECHAT_TOOL_OUTPUT_DIR = (Join-Path $ProjectDir 'content')
$env:WECHAT_TOOL_ENABLE_CONSOLE_LOG = '0'

function Write-Banner([string]$Subtitle) {
    $Line = '=' * 48
    Write-Host ''
    Write-Host $Line -ForegroundColor Cyan
    Write-Host ('  wxMoments  |  ' + $Subtitle) -ForegroundColor Cyan
    Write-Host $Line -ForegroundColor Cyan
    Write-Host ''
}
function Write-Step([string]$Text) { Write-Host ('  - ' + $Text) -ForegroundColor Gray }
function Write-Ok([string]$Text) { Write-Host ('  ' + $Text) -ForegroundColor Green }
function Write-Err([string]$Text) { Write-Host ('  ' + $Text) -ForegroundColor Red }

function Get-Fingerprint {
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Requirements).Hash
    $version = (& $PythonExe -c 'import sys; print(sys.version)' 2>$null)
    return ($hash + ':' + $version.Trim())
}

function Test-CorePackages {
    & $PythonExe -c 'import fastapi, uvicorn, bs4, lxml, Crypto, PIL, httpx, requests, cryptography, reportlab, zstandard' 2>$null
    return ($LASTEXITCODE -eq 0)
}

function Add-InstallSummary([string]$Line) {
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Add-Content -LiteralPath $InstallLog -Value ("[" + $stamp + "] " + $Line) -Encoding UTF8
}

function Ensure-Venv {
    if (Test-Path -LiteralPath $PythonExe) { return }
    Write-Step 'Creating Python environment...'
    $launcher = Get-Command py -ErrorAction SilentlyContinue
    if ($launcher) {
        & $launcher.Source -3 -m venv $VenvDir
    } else {
        $py = Get-Command python -ErrorAction SilentlyContinue
        if (-not $py) { throw 'Python not found. Install Python 3.10+ first.' }
        & $py.Source -m venv $VenvDir
    }
    if (-not (Test-Path -LiteralPath $PythonExe)) { throw 'Could not create the Python environment.' }
    & $PythonExe -m ensurepip --upgrade
}

function Install-OptionalPackages {
    if (-not (Test-Path -LiteralPath $OptionalRequirements)) { return }
    & $PythonExe -c 'import pilk' 2>$null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Step 'Installing optional voice codec...'
    & $PythonExe -m pip install --disable-pip-version-check -r $OptionalRequirements
    if ($LASTEXITCODE -ne 0) {
        Write-Step 'Optional voice codec skipped: voice messages stay as .silk files.'
    }
}

Write-Banner 'Setup'
try {
    [IO.Directory]::CreateDirectory($RuntimeDir) | Out-Null
    Ensure-Venv
    $fingerprint = Get-Fingerprint
    $saved = ''
    if (Test-Path -LiteralPath $Stamp) { $saved = (Get-Content -LiteralPath $Stamp -Raw).Trim() }
    if ($saved -eq $fingerprint -and (Test-CorePackages)) {
        Write-Step 'Dependencies already installed.'
        exit 0
    }
    Write-Step 'Installing dependencies...'
    & $PythonExe -m ensurepip --upgrade
    if ($LASTEXITCODE -ne 0) { throw 'Could not prepare pip.' }
    & $PythonExe -m pip install --disable-pip-version-check -r $Requirements
    if ($LASTEXITCODE -ne 0) { throw 'Dependency install failed. Check your network and retry.' }
    & $PythonExe -m pip check
    if ($LASTEXITCODE -ne 0) { throw 'Dependency check failed.' }
    Install-OptionalPackages
    [IO.File]::WriteAllText($Stamp, $fingerprint)
    Add-InstallSummary 'Dependencies ready.'
    Write-Ok 'Dependencies ready.'
    exit 0
} catch {
    Write-Err $_.Exception.Message
    Add-InstallSummary ('Failed: ' + $_.Exception.Message)
    exit 1
}
