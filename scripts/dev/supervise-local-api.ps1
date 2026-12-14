# Detached supervisor for local auth and gateway.
# Cursor terminal sessions end and take child pnpm processes with them.
# Postgres and Redis stay up because Docker restarts them. This script is started
# with `Start-Process` so it is not owned by that terminal.
$ErrorActionPreference = 'Continue'
$Root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not (Test-Path (Join-Path $Root 'package.json'))) {
  $Root = 'E:\AuvoraPortable\QA\hotfix-audit-enum'
}
$LogDir = 'E:\AuvoraPortable\Logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$env:Path = "C:\Program Files\nodejs;" + $env:Path

function Test-Ready([string]$Url) {
  try {
    $response = Invoke-WebRequest -Uri $Url -TimeoutSec 4 -UseBasicParsing
    return $response.StatusCode -eq 200
  } catch {
    return $false
  }
}

function Start-ServiceProcess([string]$Name, [string]$Filter) {
  $out = Join-Path $LogDir "$Name-supervise.out"
  $err = Join-Path $LogDir "$Name-supervise.err"
  Start-Process -FilePath 'node' -ArgumentList @('scripts/cloud/with-env.mjs','pnpm','--filter',$Filter,'dev') -WorkingDirectory $Root -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err | Out-Null
}

while ($true) {
  if (-not (Test-Ready 'http://127.0.0.1:4001/ready')) {
    Start-ServiceProcess 'auth' '@auvora/auth-service'
  }
  if (-not (Test-Ready 'http://127.0.0.1:4000/health')) {
    Start-ServiceProcess 'gateway' '@auvora/gateway-service'
  }
  Start-Sleep -Seconds 30
}
