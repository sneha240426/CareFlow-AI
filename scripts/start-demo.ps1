$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$backendScript = Join-Path $PSScriptRoot "start-backend.ps1"
$frontendScript = Join-Path $PSScriptRoot "start-frontend.ps1"

$backendPort = Get-NetTCPConnection -LocalPort 5000 -State Listen -ErrorAction SilentlyContinue
$frontendPort = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue

if ($backendPort) {
    Write-Host "Backend port 5000 is already occupied; not starting another backend."
} else {
    Start-Process powershell.exe -ArgumentList "-NoExit", "-File `"$backendScript`""
}
if ($frontendPort) {
    Write-Host "Frontend port 8080 is already occupied; not starting another frontend."
} else {
    Start-Process powershell.exe -ArgumentList "-NoExit", "-File `"$frontendScript`""
}
