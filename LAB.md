# TMR Lab on Tang Nano 20K

Start the local website from PowerShell in this folder:

```powershell
./Start-Lab.ps1
```

Open **http://127.0.0.1:8765**, select the board's serial port (currently **COM7**), and click **Connect FPGA**. The page verifies the C firmware identity before enabling real experiments. It uses a local Python serial bridge, so a browser Web Serial permission prompt is unnecessary. Close other serial terminals first. Nothing is hosted externally.

Choose Add, Subtract, Multiply, or Divide, enter two signed 32-bit integers, select lanes and a bit, then click **Run on FPGA**. Each of the three RV32I CPUs executes the C calculation. The page shows each result bus after fault injection, the hardware majority vote, and an independently calculated expected answer. A single lane fault is masked; two lanes with the same flipped bit produce a wrong majority. Three faulty lanes can agree on a wrong value. A lane that disagrees with the vote is **not necessarily the faulty lane**.

All results wrap to 32 bits. Division truncates toward zero; `INT_MIN / -1` wraps to `INT_MIN`. Division by zero returns an explicit error without submitting a result. The firmware implements multiply and divide in C using shifts, adds, and subtracts because this CPU is RV32I.

**Run hardware suite** performs 192 real serial transactions: all operations, signed boundaries, divide by zero, each bit in each individual lane, multi-lane faults, and deterministic randomized cases. PASS for a two-lane fault means the expected majority failure was correctly observed. **Export results** saves the raw FPGA replies and check results as JSON. The local bridge also appends timestamped serial evidence to `site/logs/events.jsonl`.

**Clear faults** deselects lanes and clears FPGA diagnostic snapshots. Faults are automatically scoped to a single result-store transaction, even when the page retains its lane selection for the next experiment. This action does not reboot the FPGA.

## Build, program, and test

```powershell
./build.ps1                         # C firmware, RTL tests, synthesis, route, pack, manifest
./scripts/flash-lab.ps1             # verify source hashes, program boot flash, readback verify
# Power-cycle USB for two seconds after programming on this board.
./Start-Lab.ps1
. ./scripts/env.ps1
& $python site/tests/test_server.py
& $python scripts/test-lab-hardware.py --repeat 3
./Stop-Lab.ps1                      # stop this project's local service and release serial
```

No administrator permission is needed for these commands with the installed drivers. The tools remain in the parent `FPGA Project/tools` folder. The original complete 8 MiB flash backup is `build/original-flash.bin`; the preceding working Hello world design is preserved in `build/hello-world-backup/`. The new bitstream is `build/tmr-demo.fs`, with source and artifact SHA-256 hashes in `build/manifest.json`.

The board/USB combination previously became serial-silent after warm JTAG reloads; a real USB power cycle restored flash boot. Upload completion alone does not establish that the firmware is running. The website's INFO handshake and hardware tests establish that separately. Legacy `test-hardware.py` and `tmr_tb.sv` target the archived Hello world firmware and are not used by the new build.

## Implementation boundary

`os/os.c` contains arithmetic, parsing, serial replies, and diagnostic control. Existing Verilog implements the CPU, memory, UART, and voter. The necessary new Verilog in `SoC.v` adds a memory-mapped XOR injection hook and snapshots. It changes a chosen bit of the result **store data before the actual hardware voter**. It does not physically disturb FPGA cells, flip CPU registers, or test radiation tolerance. The shared memory, clock, reset, voter, and UART remain common resources; this is not full-system TMR.

The top 256 bytes of the 32 KiB address space are reserved; stack starts at `0x7f00`. Diagnostic registers are word accesses at `0x7f00`: control/lane mask (+0; bit31 clears snapshots), XOR mask (+4), result submission (+8), voted snapshot (+12), lane snapshots (+16/+20/+24), valid/disagreement (+28), sample counter (+32). UART remains at `0x7ffd`/`0x7ffe`, LEDs at `0x7fff`.

The serial protocol is newline-delimited ASCII, 57600 8N1, firmware `tmr-lab-c-v2` / protocol 2. **Each input byte is echoed as `@hh\n`; wait for that acknowledgment and verify its hex value before sending the next byte.** This provides flow control for the one-byte receive buffer. `INFO` queries firmware identity; `RESET` clears diagnostic state; `CALC <id> <add|sub|mul|div> <A:8hex> <B:8hex> <lanes:0..7> <bit:0..31>` returns one JSON line. Wait for the complete command reply before the next command. The bridge correlates IDs, rejects byte mismatches and stale frames, and times out rather than substituting simulated results. The website implements this transport automatically.

The command-line hardware test runs three 192-case suites plus an exhaustive 256-case lane-mask/bit matrix, followed by clean-operation and diagnostic-reset recovery checks. Firmware-only updates can reuse the routed circuit with `scripts/update-firmware-image.ps1` after a verified route cache is saved: the update rejects any change to cells, connections, nets, ports, primitive definitions, or parameters other than BRAM initialization. Ordinary `build.ps1` always performs a full route.
