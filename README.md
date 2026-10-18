# Tang Nano 20K TMR demo

Three RV32I CPUs run C arithmetic in lockstep. A local website sends add, subtract, multiply, and divide commands over USB serial, selects transient bit flips before the result voter, and displays all three lanes, the hardware vote, and an independent expected result. See [LAB.md](LAB.md) for full usage and protocol details.

The Windows build uses **Yosys, nextpnr-himbaechel, Apicula, openFPGALoader, Icarus Verilog, and xPack RISC-V GCC**. No proprietary Gowin software or license is required. Apicula's open-source packer is named `gowin_pack` because it targets this chip family.

All tools and downloads are in the parent `FPGA Project` folder. This repository is the active project. The earlier PicoRV32 checkout in the parent folder is not used by this demo.

From PowerShell in this directory:

```powershell
./build.ps1                         # rebuild firmware, test RTL, synthesize, route, pack, validate
./scripts/test-simulation.ps1       # C serial integration, exhaustive injection, RAM/IO/UART
./scripts/flash-lab.ps1             # program and readback-verify boot flash
./Start-Lab.ps1                     # website: http://127.0.0.1:8765
. ./scripts/env.ps1
& $python scripts/test-lab-hardware.py --repeat 3 # real board through website API
./Stop-Lab.ps1                      # stop local server and release serial
```

The flash backup is `build/original-flash.bin`; preserve it. The bitstream is `build/tmr-demo.fs`. `build/manifest.json` records source and artifact hashes, the upstream commit, tool versions, and routed timing. The flash script rejects a stale or modified build.

**Observed hardware limitation:** on this Windows/board/driver combination, a JTAG warm reload left UART output silent. A USB power cycle restored the demo. After programming, unplug USB for two seconds and reconnect, then connect in the website to verify the C firmware handshake. Do not treat an upload-success message as a successful boot.

The FT2232 JTAG interface A uses WinUSB, and interface B retains its FTDI serial driver. The serial test discovers channel B automatically. Device-driver installation needs administrator access once; normal builds and programming run without elevation. The parent `scripts/admin-session.ps1` is a temporary, three-hour-limited session with fixed board-maintenance actions and a log; it is not installed as a system service.

Pin 4 provides the onboard 27 MHz oscillator. The PLL supplies a 13.5 MHz system clock, giving the routed CPU and peripherals substantial timing margin. Serial runs at 57,600 baud with byte acknowledgments. Reset stays asserted while the PLL is unlocked and for 128 stable clocks afterward. Pin 87 is the active-high reset button; the button inputs explicitly use pull-down resistors so they idle low. The UART receiver synchronizes its input, validates framing, and publishes only complete bytes.

Tests check the compiled C firmware through simulated UART, every lane-mask/bit-position combination in the actual injection/voter logic, separate synthesized PC/register state, RAM/IO behavior, and live serial arithmetic/fault responses. Bit flips are controlled result-bus XOR injection in FPGA logic; physical cell upsets are not performed. See `TEST-RESULTS.md` and `logs/` for recorded results. Legacy Hello world tools/results are retained for reference; they do not validate the new C command firmware.
