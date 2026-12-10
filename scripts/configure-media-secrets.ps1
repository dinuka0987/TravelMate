$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path $PSScriptRoot -Parent
Set-Location -LiteralPath $projectDirectory
$nodeDirectory = Get-ChildItem .tools -Directory -Filter 'node-v*-win-x64' | Select-Object -First 1
$env:PATH = "$($nodeDirectory.FullName);$env:PATH"
Write-Host 'TravelMate: secure Cloudinary setup' -ForegroundColor Cyan
Write-Host 'Cloud name: euivpndz'
Write-Host 'Find your API key and API secret in Cloudinary Console Settings > API Keys.'
Write-Host 'Enter them here. Do not paste the API secret into chat.'
$env:TRAVELMATE_CLOUDINARY_API_KEY = Read-Host 'Cloudinary API key'
$protectedSecret = Read-Host 'Cloudinary API secret (hidden)' -AsSecureString
$secretPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($protectedSecret)
try {
    $env:TRAVELMATE_CLOUDINARY_API_SECRET = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($secretPointer)
    & (Join-Path $nodeDirectory.FullName 'node.exe') (Join-Path $PSScriptRoot 'configure-media-secrets.cjs')
    if ($LASTEXITCODE -ne 0) { Write-Host 'Setup did not finish. Correct the reported issue and rerun this script.' -ForegroundColor Yellow }
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($secretPointer)
    Remove-Item Env:TRAVELMATE_CLOUDINARY_API_KEY -ErrorAction SilentlyContinue
    Remove-Item Env:TRAVELMATE_CLOUDINARY_API_SECRET -ErrorAction SilentlyContinue
}
Read-Host 'Press Enter to close this setup window'
