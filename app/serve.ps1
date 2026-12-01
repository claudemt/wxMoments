$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectDir
$RuntimeDir = Join-Path $ProjectDir 'runtime'
$VenvDir = Join-Path $RuntimeDir '.venv'
$PythonExe = Join-Path $VenvDir 'Scripts\python.exe'
$Stamp = Join-Path $RuntimeDir '.installed'
$Port = 8756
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

function Stop-PortListener([int]$Port) {
    $listeners = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    foreach ($listener in $listeners) {
        $procId = $listener.OwningProcess
        $proc = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $procId)
        $cmdLine = [string]$proc.CommandLine
        if (-not $cmdLine.Contains($ProjectDir)) {
            Write-Err ("Port " + $Port + " is occupied by another process. Close it and retry.")
            exit 1
        }
        Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
    }
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 250
        if (-not (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)) { return }
    }
    if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
        Write-Err ("Port " + $Port + " is still in use.")
        exit 1
    }
}

Write-Banner 'Local server'

if (-not (Test-Path -LiteralPath $Stamp)) {
    Write-Err 'Dependencies are not installed. Run install.bat first.'
    exit 1
}

$configPath = Join-Path $ProjectDir 'config\config.json'
if (-not (Test-Path -LiteralPath $configPath)) {
    Copy-Item -LiteralPath (Join-Path $ProjectDir 'config\config.example.json') -Destination $configPath
}

Stop-PortListener $Port

Write-Host ('  - Local:  ') -ForegroundColor Gray -NoNewline
Write-Host ('http://127.0.0.1:' + $Port + '/') -ForegroundColor White
Write-Host '  - Stop:   Ctrl+C or close this window' -ForegroundColor Gray
Write-Host ''

& $PythonExe -m app.server
$code = $LASTEXITCODE
exit $code
