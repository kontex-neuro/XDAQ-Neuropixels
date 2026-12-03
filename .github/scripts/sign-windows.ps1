# Authenticode-sign files with the Kontex EV certificate held in Google Cloud KMS.
#
# Needs, from the workflow: google-github-actions/auth already run, the Google Cloud
# KMS CNG provider installed, $env:EV_CERT_PATH (the public certificate) and
# $env:KMS_KEY_PATH (the KMS key version resource name).
#
#   pwsh .github/scripts/sign-windows.ps1 path\to\a.exe path\to\b.dll
param(
    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
    [string[]] $Files
)
$ErrorActionPreference = "Stop"

if (-not $env:KMS_KEY_PATH) { throw "KMS_KEY_PATH is not set" }
if (-not (Test-Path $env:EV_CERT_PATH)) { throw "EV certificate not found at '$env:EV_CERT_PATH'" }

$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" |
    Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName
if (-not $signtool) { throw "signtool.exe not found" }

foreach ($file in $Files) {
    if (-not (Test-Path $file)) { throw "File to sign not found: $file" }
    Write-Output "Signing $file"

    $maxAttempts = 3
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        & $signtool sign /v /fd sha256 /tr http://timestamp.digicert.com /td sha256 `
            /csp "Google Cloud KMS Provider" `
            /kc "$env:KMS_KEY_PATH" `
            /f "$env:EV_CERT_PATH" `
            "$file"
        if ($LASTEXITCODE -eq 0) { break }
        if ($attempt -eq $maxAttempts) { throw "signtool sign failed after $maxAttempts attempts: $file" }
        Write-Output "signtool sign failed (attempt $attempt), retrying in 15 seconds..."
        Start-Sleep -Seconds 15
    }

    & $signtool verify /pa "$file"
    if ($LASTEXITCODE -ne 0) { throw "Signature verification failed: $file" }
}
