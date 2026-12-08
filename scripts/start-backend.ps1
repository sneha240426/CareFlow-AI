$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..\backend")
if (-not (Test-Path ".\venv\Scripts\python.exe")) {
    throw "Backend virtual environment not found at backend\venv."
}
& .\venv\Scripts\python.exe app.py
