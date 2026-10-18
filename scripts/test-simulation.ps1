$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
Push-Location $repoRoot
try {
    & $python scripts/lab_vectors.py
    foreach($test in @('uart_rx','ramio','injection','lab')) {
        & iverilog -g2012 -Isrc -s "${test}_tb" -o "build/${test}_tb.vvp" tests/Clock27_model.v src/RAM.v src/RAMIO.v src/Registers.v src/Core.v src/SoC.v src/Top.v src/UartRx.v src/UartTx.v "tests/${test}_tb.sv" > "logs/${test}-compile.log" 2>&1
        if ($LASTEXITCODE) { throw "$test compile failed; see logs/$test-compile.log" }
        & vvp "build/${test}_tb.vvp" > "logs/${test}-simulation.log" 2>&1
        if ($LASTEXITCODE) { throw "$test simulation failed; see logs/$test-simulation.log" }
        if ((Get-Content "logs/${test}-simulation.log" -Raw) -notmatch '_SIM_PASS') { throw "$test did not pass" }
        Get-Content "logs/${test}-simulation.log" | Select-String '_SIM_PASS'
    }
    & $python scripts/lab_vectors.py logs/lab-simulation.log
    if ($LASTEXITCODE) { throw 'C firmware arithmetic/telemetry validation failed' }
} finally { Pop-Location }
