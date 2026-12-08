$ApiBaseUrl = if ($args.Count -gt 0) { $args[0] } else { "http://127.0.0.1:5000" }
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location (Join-Path $root "frontend")
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080 "--dart-define=CAREFLOW_API_BASE_URL=$ApiBaseUrl"
