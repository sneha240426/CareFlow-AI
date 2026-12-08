$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$release = Join-Path $root "frontend\build\web"
if (-not (Test-Path $release)) {
    throw "Release build not found. Run scripts\build-release.ps1 first."
}
Set-Location $release
python -m http.server 8080 --bind 127.0.0.1
