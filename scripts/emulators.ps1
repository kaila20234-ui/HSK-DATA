param(
    [string]$JavaHome = "C:\Program Files\Android\Android Studio\jbr",
    [string]$ProjectId = "demo-hsk-data"
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$functionsEnvLocal = Join-Path $projectRoot "functions\.env.local"
$emulatorPorts = @(9099, 5001, 8080, 9199, 4000, 4400, 4500)
$stoppedProcessIds = @{}

if (Test-Path -LiteralPath $functionsEnvLocal) {
    $appEnvLines = @(
        Select-String -Path $functionsEnvLocal -Pattern '^\s*APP_ENV\s*='
    )
    if ($appEnvLines.Count -eq 0) {
        Add-Content -LiteralPath $functionsEnvLocal -Value "APP_ENV=staging"
    } elseif (@($appEnvLines | Where-Object { $_.Line -notmatch '^\s*APP_ENV\s*=\s*staging\s*$' }).Count -gt 0) {
        throw "The emulator requires APP_ENV=staging in functions/.env.local."
    }
    $regionLines = @(
        Select-String -Path $functionsEnvLocal -Pattern '^\s*FUNCTIONS_REGION\s*='
    )
    if ($regionLines.Count -eq 0) {
        Add-Content -LiteralPath $functionsEnvLocal -Value "FUNCTIONS_REGION=us-central1"
    } elseif (@($regionLines | Where-Object { $_.Line -notmatch '^\s*FUNCTIONS_REGION\s*=\s*us-central1\s*$' }).Count -gt 0) {
        throw "The local emulator uses FUNCTIONS_REGION=us-central1."
    }
} else {
    Set-Content -LiteralPath $functionsEnvLocal -Value @(
        "APP_ENV=staging"
        "FUNCTIONS_REGION=us-central1"
    ) -Encoding ASCII
}

if (-not (Test-Path -LiteralPath (Join-Path $JavaHome "bin\java.exe"))) {
    throw "Java was not found under '$JavaHome'. Install Android Studio or pass -JavaHome."
}

$env:JAVA_HOME = $JavaHome
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
$env:APP_ENV = "staging"
if (-not $env:PAYSTACK_SECRET_KEY) {
    $env:PAYSTACK_SECRET_KEY = "sk_test_emulator_placeholder"
}

foreach ($port in $emulatorPorts) {
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
    foreach ($listener in $listeners) {
        $listenerProcessId = [int]$listener.OwningProcess
        if ($listenerProcessId -eq 0 -or $stoppedProcessIds.ContainsKey($listenerProcessId)) {
            continue
        }

        $processInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $listenerProcessId"
        $commandLine = [string]$processInfo.CommandLine
        $isFirebaseEmulator = $commandLine -match '(?i)firebase-tools|firebase\s+emulators|cloud-(auth|firestore)-emulator|cloud-functions-emulator'
        if (-not $isFirebaseEmulator) {
            throw "Port $port is held by PID $listenerProcessId, which is not identifiable as a Firebase emulator. Stop it yourself, then rerun this script."
        }

        Write-Host "Stopping stale Firebase emulator process $listenerProcessId on port $port."
        Stop-Process -Id $listenerProcessId
        $stoppedProcessIds[$listenerProcessId] = $true
    }
}

foreach ($port in $emulatorPorts) {
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    do {
        $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
        if ($listeners.Count -eq 0) {
            break
        }
        Start-Sleep -Milliseconds 250
    } while ([DateTime]::UtcNow -lt $deadline)

    if ($listeners.Count -gt 0) {
        throw "Port $port did not become available after stopping its stale Firebase emulator."
    }
}

Push-Location $projectRoot
try {
    New-Item -ItemType Directory -Path (Join-Path $projectRoot "emulator-data") -Force | Out-Null

    & npm --prefix functions run build
    if ($LASTEXITCODE -ne 0) {
        throw "Functions build failed with exit code $LASTEXITCODE."
    }

    & firebase emulators:start --project $ProjectId --only auth,firestore,functions,storage --import ./emulator-data --export-on-exit ./emulator-data
    if ($LASTEXITCODE -ne 0) {
        throw "Firebase emulators exited with code $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}
