param(
    [switch]$InstallOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath (Join-Path $projectRoot 'backend')
if (-not (Test-Path -LiteralPath '.venv')) {
    python -m venv .venv
}
$dependencyMarker = '.venv\.deps-ready'
if (-not (Test-Path -LiteralPath $dependencyMarker) -or (Get-Item -LiteralPath 'requirements.txt').LastWriteTimeUtc -gt (Get-Item -LiteralPath $dependencyMarker).LastWriteTimeUtc) {
    & '.\.venv\Scripts\python.exe' -m pip install -r requirements.txt
    New-Item -ItemType File -Force -Path $dependencyMarker | Out-Null
}
if ($InstallOnly) {
    return
}
& '.\.venv\Scripts\python.exe' -m uvicorn app.main:app --host 127.0.0.1 --port 8000
