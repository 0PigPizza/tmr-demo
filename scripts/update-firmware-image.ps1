$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
Push-Location $repoRoot
try {
    & "$PSScriptRoot/build-firmware.ps1"
    & yosys -Q -T -l logs/synthesis.log -p 'read_verilog -sv -Isrc src/Clock27.v src/RAM.v src/RAMIO.v src/Registers.v src/Core.v src/SoC.v src/Top.v src/UartRx.v src/UartTx.v; synth_gowin -top Top -family gw2a -nowidelut -json build/tmr-synth.json; check -assert' > logs/synthesis-console.log 2>&1
    if($LASTEXITCODE){throw 'Synthesis failed'}
    & $python scripts/verify-netlist.py
    if($LASTEXITCODE){throw 'Independent core state check failed'}
    & $python scripts/reuse-firmware-route.py
    if($LASTEXITCODE){throw 'Firmware update changes the circuit: run scripts/build-fpga.ps1 for full routing'}
    & $python "$workspaceRoot/tools/oss-cad-suite/bin/gowin_pack-script.py" -d GW2A-18C -o build/tmr-demo.fs build/tmr-routed.json > logs/pack.log 2>&1
    if($LASTEXITCODE){throw 'Pack failed'}
    & $python scripts/manifest.py
    if($LASTEXITCODE){throw 'Manifest validation failed'}
} finally {Pop-Location}
