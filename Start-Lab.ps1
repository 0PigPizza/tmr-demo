param([int]$Port=8765)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/scripts/env.ps1"
$url="http://127.0.0.1:$Port"
try { $status=Invoke-RestMethod "$url/api/status" -TimeoutSec 2 } catch { $status=$null }
if (!$status) {
    New-Item -ItemType Directory -Force "$PSScriptRoot/site/logs" | Out-Null
    $process=Start-Process -FilePath $python -ArgumentList @('"'+"$PSScriptRoot/site/server.py"+'"','--port',"$Port") -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -RedirectStandardOutput "$PSScriptRoot/site/logs/server.log" -RedirectStandardError "$PSScriptRoot/site/logs/server-error.log" -PassThru
    $process.Id | Set-Content "$PSScriptRoot/site/logs/server.pid"
    for($i=0;$i -lt 30;$i++) {
        Start-Sleep -Milliseconds 200
        try { $status=Invoke-RestMethod "$url/api/status" -TimeoutSec 1; break } catch { }
    }
    if(!$status) { throw 'Local server did not start; see site/logs/server-error.log' }
}
Write-Output "TMR Lab is running at $url"
