$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host 'Windows release built. Compile installer/MovieHub.iss to create the installer.'
} finally {
    Pop-Location
}
