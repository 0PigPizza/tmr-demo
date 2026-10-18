$ErrorActionPreference='Stop'
$pidPath=Join-Path $PSScriptRoot 'site/logs/server.pid'
if(Test-Path -LiteralPath $pidPath) {
    $labPid=[int](Get-Content -LiteralPath $pidPath)
    $process=Get-CimInstance Win32_Process -Filter "ProcessId=$labPid"
    $serverPath=(Join-Path $PSScriptRoot 'site/server.py').Replace('/','\')
    if($process -and $process.CommandLine.Replace('/','\').Contains($serverPath)) { Stop-Process -Id $labPid }
    Remove-Item -LiteralPath $pidPath
}
