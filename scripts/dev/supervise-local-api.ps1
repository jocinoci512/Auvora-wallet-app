# Detached supervisor for local auth and gateway.
# Cursor terminal sessions end and take child pnpm processes with them.
# Postgres and Redis stay up because Docker restarts them. Start this script
# with Start-Process so it is not owned by that terminal.
$ErrorActionPreference = 'Continue'
$Root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if (-not (Test-Path (Join-Path $Root 'package.json'))) {
  $Root = 'E:\AuvoraPortable\QA\hotfix-audit-enum'
}
$LogDir = 'E:\AuvoraPortable\Logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$env:Path = "C:\Program Files\nodejs;" + $env:Path

$LockFile = Join-Path $LogDir 'api-supervisor.lock'
$StateFile = Join-Path $LogDir 'api-supervisor-children.json'
$StopFile = Join-Path $LogDir 'api-supervisor.stop'
$MaxLogBytes = 2MB
$GraceSeconds = 90
$MaxAttempts = 5

function Test-Http([string]$Url) {
  try {
    $response = Invoke-WebRequest -Uri $Url -TimeoutSec 4 -UseBasicParsing
    return $response.StatusCode -eq 200
  } catch {
    return $false
  }
}

function Test-TcpPort([int]$Port) {
  $client = New-Object System.Net.Sockets.TcpClient
  try {
    $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
    $ok = $async.AsyncWaitHandle.WaitOne(1500, $false)
    if (-not $ok) { return $false }
    $client.EndConnect($async)
    return $true
  } catch {
    return $false
  } finally {
    $client.Close()
  }
}

function Test-Dependencies {
  return (Test-TcpPort 5432) -and (Test-TcpPort 6379)
}

function Get-State {
  if (-not (Test-Path $StateFile)) {
    return @{
      auth = @{ pid = 0; started = 0; attempts = 0; nextAllowed = 0 }
      gateway = @{ pid = 0; started = 0; attempts = 0; nextAllowed = 0 }
    }
  }
  try {
    return (Get-Content $StateFile -Raw | ConvertFrom-Json)
  } catch {
    return @{
      auth = @{ pid = 0; started = 0; attempts = 0; nextAllowed = 0 }
      gateway = @{ pid = 0; started = 0; attempts = 0; nextAllowed = 0 }
    }
  }
}

function Save-State($State) {
  $State | ConvertTo-Json -Depth 4 | Set-Content -Path $StateFile -Encoding ascii
}

function Test-ProcessAlive([int]$ProcessId) {
  if ($ProcessId -le 0) { return $false }
  return $null -ne (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)
}

function Rotate-Log([string]$Path) {
  if (-not (Test-Path $Path)) { return }
  $item = Get-Item $Path
  if ($item.Length -lt $MaxLogBytes) { return }
  $third = "$Path.3"
  $second = "$Path.2"
  $first = "$Path.1"
  if (Test-Path $third) { Remove-Item $third -Force }
  if (Test-Path $second) { Move-Item $second $third -Force }
  if (Test-Path $first) { Move-Item $first $second -Force }
  Move-Item $Path $first -Force
}

function Test-ServiceCommand([int]$ProcessId) {
  if ($ProcessId -le 0) { return $false }
  $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
  if ($null -eq $proc) { return $false }
  $cmd = [string]$proc.CommandLine
  return $cmd -match 'with-env\.mjs|@auvora/(auth-service|gateway-service)|services[\\/](auth|gateway)|nest start'
}

function Stop-Tracked([int]$ProcessId) {
  if ($ProcessId -le 0) { return $true }
  if (-not (Test-ProcessAlive $ProcessId)) { return $true }
  if (-not (Test-ServiceCommand $ProcessId)) {
    Write-Warning "Refused to stop PID $ProcessId because it is not an Auvora API process."
    return $false
  }
  & taskkill.exe /PID $ProcessId /T /F | Out-Null
  Start-Sleep -Milliseconds 400
  if (Test-ProcessAlive $ProcessId) {
    Write-Warning "PID $ProcessId was still running after stop."
    return $false
  }
  return $true
}

function Start-Tracked([string]$Name, [string]$Filter, $Entry) {
  $out = Join-Path $LogDir "$Name-supervise.out"
  $err = Join-Path $LogDir "$Name-supervise.err"
  Rotate-Log $out
  Rotate-Log $err
  $proc = Start-Process -FilePath 'node' -ArgumentList @('scripts/cloud/with-env.mjs','pnpm','--filter',$Filter,'dev') -WorkingDirectory $Root -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
  $Entry.pid = $proc.Id
  $Entry.started = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $Entry.attempts = [int]$Entry.attempts + 1
  $backoff = [Math]::Min(300, [Math]::Pow(2, [Math]::Min([int]$Entry.attempts, 8)))
  $Entry.nextAllowed = $Entry.started + $backoff
}

function Get-ListenerPid([int]$Port) {
  $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
  if ($null -eq $conn) { return 0 }
  return [int]$conn.OwningProcess
}

function Update-Service($Name, $Filter, $ReadyUrl, $Port, $State, [bool]$DependenciesReady) {
  $entry = $State.$Name
  $alive = Test-ProcessAlive ([int]$entry.pid)
  $ready = Test-Http $ReadyUrl
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  if ($ready) {
    $entry.attempts = 0
    if (-not $alive) {
      $listener = Get-ListenerPid $Port
      if ($listener -gt 0 -and (Test-ServiceCommand $listener)) { $entry.pid = $listener }
    }
    return
  }
  if (-not $DependenciesReady) { return }
  if ($alive -and (($now - [int64]$entry.started) -lt $GraceSeconds)) { return }
  if ($alive) {
    Stop-Tracked ([int]$entry.pid)
    $entry.pid = 0
  }
  if ($now -lt [int64]$entry.nextAllowed) { return }
  if ([int]$entry.attempts -ge $MaxAttempts -and ($now - [int64]$entry.nextAllowed) -lt 60) { return }
  Start-Tracked $Name $Filter $entry
}

if (Test-Path $StopFile) { Remove-Item $StopFile -Force }
if (Test-Path $LockFile) {
  $existing = 0
  [void][int]::TryParse((Get-Content $LockFile -ErrorAction SilentlyContinue | Select-Object -First 1), [ref]$existing)
  if (Test-ProcessAlive $existing) { exit 0 }
}
Set-Content -Path $LockFile -Value $PID -Encoding ascii

try {
  while (-not (Test-Path $StopFile)) {
    $state = Get-State
    $deps = Test-Dependencies
    Update-Service 'auth' '@auvora/auth-service' 'http://127.0.0.1:4001/ready' 4001 $state $deps
    $authReady = Test-Http 'http://127.0.0.1:4001/ready'
    Update-Service 'gateway' '@auvora/gateway-service' 'http://127.0.0.1:4000/health' 4000 $state $authReady
    Save-State $state
    Start-Sleep -Seconds 10
  }
} finally {
  $state = Get-State
  Stop-Tracked ([int]$state.auth.pid)
  Stop-Tracked ([int]$state.gateway.pid)
  if (Test-Path $LockFile) {
    $owner = Get-Content $LockFile -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($owner -eq "$PID") { Remove-Item $LockFile -Force -ErrorAction SilentlyContinue }
  }
  if (Test-Path $StopFile) { Remove-Item $StopFile -Force -ErrorAction SilentlyContinue }
}
