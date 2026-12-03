param([int]$PackVersion = 1)

$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath $PSScriptRoot
try {
    & (Join-Path $PSScriptRoot 'build-release-public.ps1')
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    dart run tool/export_gacha_pack.dart $PackVersion
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}
