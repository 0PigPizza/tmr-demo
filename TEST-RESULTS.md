# TMR Lab validation — Tang Nano 20K

Final application: three RV32I cores running `os/os.c`, local serial website at http://127.0.0.1:8765, firmware `tmr-lab-c-v2`, protocol 2, 57,600 baud / 8N1. The 27 MHz oscillator feeds a 13.5 MHz PLL output. All arithmetic, parsing, acknowledgments, and test control execute in C. The FPGA UART, result-bus XOR hook, snapshot registers, and majority voters require HDL. No proprietary Gowin tools were used.

| Check | Result | Evidence |
|---|---|---|
| C firmware build | PASS | RV32I, freestanding, no runtime library; 4,628 bytes text + 12 bytes data; no compiler warnings |
| UART receiver RTL | PASS | 770 assertions: all 256 byte values, phase jitter, false start, invalid stop, stable complete data, acknowledgment; `logs/uart_rx-simulation.log` |
| RAM / IO / UART RTL | PASS | 26 read checks, byte/halfword/word stores and sign extension, LED, loopback, reset; `logs/ramio-simulation.log` |
| Injection / voter RTL | PASS | 2,306 assertions; all 8 lane masks × 32 bit positions, snapshots, counters, clear/recovery, ordinary RAM writes unaffected; `logs/injection-simulation.log` |
| Compiled C on three simulated CPUs | PASS | 20 arithmetic/fault/error vectors, 4 parser rejections, INFO resynchronization and RESET; actual UART with byte acknowledgment; `logs/lab-simulation.log` |
| UART hardware isolation | PASS | Replacement receiver: 1,256 exact byte round trips, all 256 values plus 1,000 random values with phase variation; tested at 27 MHz / 115,200 baud before final clock reduction; `logs/uart-diagnostic-hardware.json` |
| Synthesized replicas | PASS | Three separate 32-bit PCs and three separate 992-bit register banks; `logs/netlist-verification.json` |
| Routed timing / PLL / reset pads | PASS | 27.16 MHz achieved versus 13.50 MHz required; PLL divider and active-high button pull-downs verified; `build/timing.json`, `build/manifest.json` |
| Full application through website HTTP API and real serial | PASS | 832 checked requests in 203.08 seconds: three 192-case suites plus a complete 256-case lane-mask/bit matrix; two additional clean-operation / reset recovery checks; `logs/lab-hardware.json` |
| Boot flash write/readback | PASS | Complete final image verified by openFPGALoader; `logs/lab-flash.log` |
| Browser hardware suite / export | PASS | 192/192 real requests, 0 failures, 47.6 seconds; independent BigInt reference; exported JSON rechecked with Python; `logs/lab-browser-export.json` |
| Browser manual controls / layout | PASS | Add/subtract/multiply/divide, zero division, one/two/three lane faults, sign-bit injection, clear, input validation; desktop and phone widths; no console errors; `logs/lab-browser-ui.json`, `logs/lab-browser.jpg` |
| Cold flash boot | PASS | User-confirmed USB power cycle; Windows USB arrival at 10:28:35 local, after final flash verification at 10:04:54. C firmware identified over serial without programming or FPGA reset; 192/192 arithmetic/fault/error requests plus clean-operation and clear/recovery checks passed; `logs/lab-coldboot.json`, `logs/lab-coldboot-usb.json` |

The hardware suite checks the C result, all three post-injection lane words, actual hardware majority, disagreement bits, valid flag, and a monotonic FPGA sample counter against a Python reference. The browser independently checks results using JavaScript BigInt. Together, the API, browser, and cold-boot suites passed **1,216 real hardware test cases**, plus manual checks and reset recovery. Two-lane and three-lane wrong-majority outcomes are expected fault demonstrations; PASS means the observed behavior matches that expectation. Divide by zero returns an error without submitting a sample.

Fault injection changes one selected bit of the result store bus in selected CPU lanes before a hardware majority vote. It does not disturb physical FPGA cells or demonstrate radiation tolerance. Memory, clock, reset, peripherals, and voters remain shared resources.

## Bring-up findings preserved

The original UART receiver corrupted an isolated hardware echo at sample 12 (`0x81` sent, `0x01` received), without a CPU or C parser involved. The replacement synchronizes the asynchronous input, checks start/stop framing, and holds a completed byte separately from the shifting register. The replacement passed 1,000 preliminary random echoes and the subsequent 1,256-case isolation test. Protocol 2 also verifies a byte echo before sending the next character. Mismatches and timeouts mark the connection unhealthy instead of accepting corrupted requests or substituting simulated results.

Earlier 27 MHz routes missed timing. The final clock reduction provides margin; the recorded passing timing belongs to the final configuration. Legacy Hello world results and its earlier warm-reload limitation are archived in `TEST-RESULTS-HELLO-WORLD.md` and `build/hello-world-backup/`. The legacy results do not validate this arithmetic firmware.

Final bitstream SHA-256: `8eaf3bfd2ea0195fd8df2709454dc278a8ab324ad3c2aab36ebc6a0d2503373c`.

The complete original 8 MiB flash backup remains `build/original-flash.bin`, SHA-256 `e5bf8c5b7c6c89cd23fcf594fbf8487d1c2802229c2eb83cb78460083018a139`. Raw serial evidence is appended to `site/logs/events.jsonl`; source and artifact hashes are in `build/manifest.json`.
