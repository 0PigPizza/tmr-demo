$ErrorActionPreference='Stop'
. "$PSScriptRoot/env.ps1"
New-Item -ItemType Directory -Force "$repoRoot/build", "$repoRoot/logs" | Out-Null
Push-Location $repoRoot
try {
    & $python configuration-generate.py
    if ($LASTEXITCODE) { throw 'Configuration generation failed' }
    & riscv-none-elf-gcc -O0 -g -nostartfiles -ffreestanding -nostdlib -fno-toplevel-reorder -fno-pic -march=rv32i -mabi=ilp32 -mstrict-align -Wfatal-errors -Wall -Wextra -pedantic -Wconversion -Wshadow '-Wl,-Ttext=0x0' '-Wl,--no-relax' os/os_start.S os/os.c -Ios -o build/os.elf > logs/firmware.log 2>&1
    if ($LASTEXITCODE) { throw 'Firmware compile failed; see logs/firmware.log' }
    & riscv-none-elf-objcopy build/os.elf -O binary build/os.bin
    if ($LASTEXITCODE) { throw 'objcopy failed' }
    & riscv-none-elf-objdump -d -S build/os.elf > build/os.lst
    & $python scripts/bin-to-mem.py
    if ($LASTEXITCODE) { throw 'Memory image generation failed' }
    & riscv-none-elf-size build/os.elf
} finally { Pop-Location }
