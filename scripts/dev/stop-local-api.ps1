# Asks the detached API supervisor to stop auth and gateway, then exit.
$LogDir = 'E:\AuvoraPortable\Logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$StopFile = Join-Path $LogDir 'api-supervisor.stop'
$LockFile = Join-Path $LogDir 'api-supervisor.lock'
Set-Content -Path $StopFile -Value 'stop' -Encoding ascii
$deadline = (Get-Date).AddSeconds(20)
while ((Test-Path $LockFile) -and (Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 500
}
if (Test-Path $LockFile) {
  Write-Error 'API supervisor did not release its lock before the shutdown timeout.'
  exit 1
}
