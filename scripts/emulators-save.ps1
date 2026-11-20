$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$exportPath = Join-Path $projectRoot "emulator-data"

Push-Location $projectRoot
try {
    & firebase emulators:export ./emulator-data --project demo-hsk-data --force
    if ($LASTEXITCODE -ne 0) {
        throw "Firebase emulator export failed with exit code $LASTEXITCODE."
    }

    $savedFileCount = @(Get-ChildItem -LiteralPath $exportPath -File -Recurse -Force).Count
    Write-Host "Saved $savedFileCount file(s) under $exportPath."
}
finally {
    Pop-Location
}
