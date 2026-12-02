param(
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Arguments = @()
)

$ErrorActionPreference = "Stop"
$Project = $null
if ($Arguments.Count -eq 2 -and $Arguments[0] -eq "--project") {
  $Project = $Arguments[1]
}
$secretNames = @(
  "PAYSTACK_SECRET_KEY",
  "PAYSTACK_WEBHOOK_SIGNING_SECRET",
  "VTPASS_API_KEY",
  "VTPASS_SECRET_KEY",
  "VTPASS_PUBLIC_KEY",
  "ADMIN_OTP_HASH_SECRET",
  "ADMIN_SMTP_HOST",
  "ADMIN_SMTP_PORT",
  "ADMIN_SMTP_USER",
  "ADMIN_SMTP_PASSWORD",
  "ADMIN_SMTP_FROM"
)

if ($null -eq $Project -or $Project -notmatch '^[a-z][a-z0-9-]{4,28}[a-z0-9]$') {
  throw "Usage: .\scripts\set-secrets.ps1 --project PROJECT_ID"
}

$firebaseCommand = Get-Command firebase.cmd -ErrorAction Stop
$firebasePath = $firebaseCommand.Source

function Set-FirebaseSecret([string]$Name, [string]$Value) {
  $startInfo = New-Object System.Diagnostics.ProcessStartInfo
  $startInfo.FileName = $env:ComSpec
  $startInfo.Arguments = '/d /s /c ""' + $firebasePath +
    '" functions:secrets:set ' + $Name + ' --data-file - --project ' +
    $Project + '"'
  $startInfo.UseShellExecute = $false
  $startInfo.CreateNoWindow = $true
  $startInfo.RedirectStandardInput = $true
  $startInfo.RedirectStandardOutput = $true
  $startInfo.RedirectStandardError = $true
  $startInfo.StandardInputEncoding = New-Object System.Text.UTF8Encoding($false)
  $process = New-Object System.Diagnostics.Process
  $process.StartInfo = $startInfo
  if (-not $process.Start()) {
    throw "Could not start Firebase CLI for $Name."
  }
  $stdout = $process.StandardOutput.ReadToEndAsync()
  $stderr = $process.StandardError.ReadToEndAsync()
  $process.StandardInput.Write($Value)
  $process.StandardInput.Close()
  $process.WaitForExit()
  $null = $stdout.GetAwaiter().GetResult()
  $null = $stderr.GetAwaiter().GetResult()
  if ($process.ExitCode -ne 0) {
    throw "Firebase CLI could not set $Name (exit code $($process.ExitCode))."
  }
}

foreach ($name in $secretNames) {
  $secureValue = Read-Host -Prompt "Enter $name (input hidden; blank generates OTP secret)" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureValue)
  try {
    $value = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    if ($name -eq "ADMIN_OTP_HASH_SECRET" -and [string]::IsNullOrWhiteSpace($value)) {
      $bytes = New-Object byte[] 48
      $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
      try {
        $rng.GetBytes($bytes)
        $value = [Convert]::ToBase64String($bytes)
      } finally {
        [Array]::Clear($bytes, 0, $bytes.Length)
        $rng.Dispose()
      }
    }
    if ([string]::IsNullOrWhiteSpace($value)) {
      throw "$name cannot be blank."
    }
    Set-FirebaseSecret -Name $name -Value $value
    $value = $null
  } finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    $value = $null
    $secureValue.Dispose()
  }
  Write-Host "Set $name."
}
