param([switch]$Hardware)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/scripts/env.ps1"
& "$PSScriptRoot/scripts/build-firmware.ps1"
& "$PSScriptRoot/scripts/test-simulation.ps1"
& $python "$PSScriptRoot/site/tests/test_server.py"
if($LASTEXITCODE) { throw 'Serial bridge unit checks failed' }
& $python "$PSScriptRoot/site/tests/test_http.py"
if($LASTEXITCODE) { throw 'Local HTTP API checks failed' }
& "$PSScriptRoot/scripts/build-fpga.ps1"
if ($Hardware) {
    & "$PSScriptRoot/Start-Lab.ps1"
    & $python "$PSScriptRoot/scripts/test-lab-hardware.py"
    if($LASTEXITCODE) { throw 'Hardware lab test failed' }
}
