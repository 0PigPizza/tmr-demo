$ErrorActionPreference='Stop'
$repoRoot=Split-Path $PSScriptRoot -Parent
$workspaceRoot=Split-Path $repoRoot -Parent
. "$workspaceRoot/scripts/env.ps1"
$python=Join-Path $workspaceRoot 'tools/oss-cad-suite/lib/python3.exe'
