# Asks the detached API supervisor to stop auth and gateway, then exit.
$LogDir = 'E:\AuvoraPortable\Logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
Set-Content -Path (Join-Path $LogDir 'api-supervisor.stop') -Value 'stop' -Encoding ascii
