#!/bin/sh
#
# tools used:
#       riscv32-unknown-elf-gcc: (g2ee5e430018) 12.2.0
#   riscv32-unknown-elf-objcopy: GNU objcopy (GNU Binutils) 2.40.0.20230214
#   riscv32-unknown-elf-objdump: GNU objdump (GNU Binutils) 2.40.0.2023021
#                           xxd: 2022-01-14 by Juergen Weigert et al.
#                           awk: GNU Awk 5.2.1, API 3.2, PMA Avon 8-g1, (GNU MPFR 4.2.1, GNU MP 6.3.0)
#
# installing toolchain:
#   RISC-V GNU Compiler Toolchain
#   https://github.com/riscv-collab/riscv-gnu-toolchain
#   ./configure --prefix=~/riscv/install --with-arch=rv32i --with-abi=ilp32
#
#   Compiling Freestanding RISC-V Programs
#   https://www.youtube.com/watch?v=ODn7vnWOptM
#
#   RISC-V Assembly Language Programming: A.1 The GNU Toolchain
#   https://github.com/johnwinans/rvalp/releases/download/v0.14/rvalp.pdf
#
set -e

PATH=$PATH:~/riscv/install/rv32i/bin
SOURCE=${1:-os.c}
OUT_DIR=${2:-.}
BIN=$OUT_DIR/os

mkdir -p "$OUT_DIR"

# Prefer the original rv32i toolchain name, but use the installed local
# Espressif bare-metal toolchain when it is the available RV32I compiler.
if [ -n "${RISCV_PREFIX:-}" ]; then
  :
elif command -v riscv32-unknown-elf-gcc >/dev/null 2>&1; then
  RISCV_PREFIX=riscv32-unknown-elf
elif [ -x "$HOME/.arduino15/packages/esp32/tools/esp-rv32/2601/bin/riscv32-esp-elf-gcc" ]; then
  RISCV_PREFIX="$HOME/.arduino15/packages/esp32/tools/esp-rv32/2601/bin/riscv32-esp-elf"
else
  echo "No RV32I toolchain found. Set RISCV_PREFIX (for example riscv32-unknown-elf)." >&2
  exit 1
fi

CC=${RISCV_PREFIX}-gcc
OBJCOPY=${RISCV_PREFIX}-objcopy
OBJDUMP=${RISCV_PREFIX}-objdump

"$CC" \
	-O0 \
	-g \
	-nostartfiles \
	-ffreestanding \
	-nostdlib \
	-fno-toplevel-reorder \
	-fno-pic \
	-march=rv32i \
	-mabi=ilp32 \
	-mstrict-align \
	-Wfatal-errors \
	-Wall -Wextra -pedantic \
	-Wconversion \
	-Wshadow \
	-Wl,-Ttext=0x0 \
	-Wl,--no-relax \
	os_start.S "$SOURCE" -I. -o "$BIN"

#	-Wpadded \

"$OBJCOPY" "$BIN" -O binary "$BIN.bin"

chmod -x "$BIN.bin"

#riscv32-unknown-elf-objdump -Mnumeric,no-aliases --source-comment -Sr $BIN > $BIN.lst
"$OBJDUMP" --source-comment -Sr "$BIN" | sed 's/[[:space:]]*$//' > "$BIN.lst"

# print 4 bytes at a time as hex in little endian mode
xxd -c 4 -e "$BIN.bin" | awk '{print $2}' > "$BIN.mem"

rm "$BIN"

ls -l "$BIN.bin" "$BIN.lst" "$BIN.mem"
