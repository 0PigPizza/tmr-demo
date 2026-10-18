$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
Push-Location $repoRoot
try {
    $manifest=Get-Content build/manifest.json -Raw | ConvertFrom-Json
    $actual=(Get-FileHash build/tmr-demo.fs -Algorithm SHA256).Hash.ToLower()
    if($manifest.artifact_sha256.'build/tmr-demo.fs' -ne $actual) { throw 'Bitstream does not match the verified build manifest' }
    foreach($source in $manifest.source_sha256.PSObject.Properties) {
        if((Get-FileHash -LiteralPath $source.Name -Algorithm SHA256).Hash.ToLower() -ne $source.Value) { throw "Stale bitstream: $($source.Name) changed; rebuild first" }
    }
    # Release UART before touching the bridge; programming uses interface A.
    try { Invoke-RestMethod http://127.0.0.1:8765/api/disconnect -Method Post -ContentType application/json -Body '{}' | Out-Null } catch { }
    & openFPGALoader -b tangnano20k --usb-serial-num 2025030317 --freq 6000000 -f --verify build/tmr-demo.fs > logs/lab-flash.log 2>&1
    if($LASTEXITCODE) { throw 'Flash programming failed; see logs/lab-flash.log' }
    Get-Content logs/lab-flash.log -Tail 8
    Write-Output 'Flash write verified. Unplug USB for two seconds, reconnect, then connect in TMR Lab.'
} finally { Pop-Location }
