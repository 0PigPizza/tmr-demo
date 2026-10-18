# Test results — Tang Nano 20K

The final image runs from SPI boot flash and continuously prints `Hello world` on **COM7, 115200 8N1**. No proprietary Gowin software was used.

| Check | Result | Evidence |
|---|---|---|
| RTL boot, fault masking and reset | PASS | 13 exact UART frames, faults in each CPU lane, 3 reset recoveries, PLL unlock recovery; 398,026 voted cycles checked |
| RAM / IO / UART RTL | PASS | 26 read checks; byte, halfword and word stores; sign extension; LED; UART loopback and reset |
| Three synthesized CPU lanes | PASS | Three independent 32-bit PCs and three separate 992-bit register banks |
| Final routed timing | PASS | 40.97 MHz achieved versus 27.00 MHz required |
| SPI flash write/readback | PASS | Complete image verified by openFPGALoader; `logs/flash-program-loader.log` |
| Physical power-on from flash | PASS | 25,978 exact UART frames in 3 × 10-second captures |
| Final running-state check | PASS | 25,898 exact UART frames in 3 capture windows |
| JTAG warm reload | FAIL | No UART output after `-r`; S2 did not restore output. USB power-cycle recovery is required on this setup. |

The warm-reload failure is retained as an observed limitation. Upload completion alone is not counted as a boot pass. Fault injection was performed in simulation, not physically on the FPGA.

The implementation adds a 27 MHz PLL, waits for lock before releasing reset, explicitly pulls active-high button inputs down, and resets pending CPU load state. Wide-LUT mapping is disabled so three CPU lanes fit. The RAM declarations were made compatible with Icarus elaboration. Tests and repeatable Windows build/programming scripts are in this directory.

Final bitstream SHA-256: `4fe12988546adf2b8f0c4db59f367009f3be3f9b24bdbd980bb9c1e8e1ac3dfe`.

The complete original 8 MiB flash backup is `build/original-flash.bin`.
Backup SHA-256: `e5bf8c5b7c6c89cd23fcf594fbf8487d1c2802229c2eb83cb78460083018a139`.

Reports: `logs/hardware-coldboot.json`, `logs/hardware-monitor.json`, `logs/netlist-verification.json`, `build/timing.json`, and `build/manifest.json`. Raw UART captures and build/programmer logs are preserved in `logs/`.
