$ApiBaseUrl = if ($args.Count -gt 0) { $args[0] } else { "http://127.0.0.1:5000" }
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location (Join-Path $root "frontend")
flutter build web --release "--dart-define=CAREFLOW_API_BASE_URL=$ApiBaseUrl"
