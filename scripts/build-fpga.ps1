$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
New-Item -ItemType Directory -Force "$repoRoot/build", "$repoRoot/logs" | Out-Null
Push-Location $repoRoot
try {
    & yosys -Q -T -l logs/synthesis.log -p 'read_verilog -sv -Isrc src/Clock27.v src/RAM.v src/RAMIO.v src/Registers.v src/Core.v src/SoC.v src/Top.v src/UartRx.v src/UartTx.v; synth_gowin -top Top -family gw2a -nowidelut -json build/tmr-synth.json; check -assert' > logs/synthesis-console.log 2>&1
    if ($LASTEXITCODE) { throw 'Synthesis failed; see logs/synthesis-console.log' }
    & $python scripts/verify-netlist.py
    if ($LASTEXITCODE) { throw 'Synthesis merged CPU lane state; see logs/netlist-verification.json' }
    & nextpnr-himbaechel --json build/tmr-synth.json --write build/tmr-routed.json --device 'GW2AR-LV18QN88C8/I7' --vopt family=GW2A-18C --vopt cst=riscv.cst --freq 13.5 --report build/timing.json > logs/nextpnr.log 2>&1
    if ($LASTEXITCODE) { throw 'Place/route or timing failed; see logs/nextpnr.log' }
    & $python scripts/apply-io-pulls.py
    if ($LASTEXITCODE) { throw 'IO electrical constraint verification failed' }
    # Invoke the bundled interpreter directly: the packer's Windows launcher
    # cannot start Python from a path containing spaces.
    & $python "$workspaceRoot/tools/oss-cad-suite/bin/gowin_pack-script.py" -d GW2A-18C -o build/tmr-demo.fs build/tmr-routed.json > logs/pack.log 2>&1
    if ($LASTEXITCODE) { throw 'Apicula packing failed; see logs/pack.log' }
    if (!(Test-Path build/tmr-demo.fs) -or (Get-Item build/tmr-demo.fs).Length -lt 1024) { throw 'Packer produced no valid output' }
    & $python scripts/manifest.py
    if ($LASTEXITCODE) { throw 'Manifest or routed timing validation failed' }
    New-Item -ItemType Directory -Force build/route-cache | Out-Null
    Copy-Item -LiteralPath build/tmr-synth.json -Destination build/route-cache/synth.json
    Copy-Item -LiteralPath build/tmr-routed.json -Destination build/route-cache/routed.json
    Copy-Item -LiteralPath build/timing.json -Destination build/route-cache/timing.json
    Copy-Item -LiteralPath build/manifest.json -Destination build/route-cache/manifest.json
    Get-FileHash build/tmr-demo.fs | Format-List
} finally { Pop-Location }
