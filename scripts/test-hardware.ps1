param([ValidateSet('load','test','flash','reload','monitor')][string]$Mode='monitor', [int]$Seconds=2, [int]$Repeats=3, [switch]$WaitForReplug)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
Push-Location $repoRoot
try {
    $extra=@()
    if($WaitForReplug) { $extra+='--wait-for-replug' }
    & $python scripts/test-hardware.py --mode $Mode --seconds $Seconds --repeats $Repeats @extra
    if ($LASTEXITCODE) { throw "Hardware $Mode failed; see logs" }
} finally { Pop-Location }
