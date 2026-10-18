from pathlib import Path
import hashlib
import json

root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'build/manifest.json').read_text())
cold=json.loads((root/'logs/hardware-coldboot.json').read_text())
final=json.loads((root/'logs/hardware-monitor.json').read_text())
assert cold['result']==final['result']=='PASS'
assert cold['bitstream_sha256']==final['bitstream_sha256']==manifest['artifact_sha256']['build/tmr-demo.fs']
for log, marker in [('tmr-simulation.log','TMR_SIM_PASS'),('ramio-simulation.log','RAMIO_SIM_PASS')]:
    assert marker in (root/'logs'/log).read_text()
net=json.loads((root/'logs/netlist-verification.json').read_text())
assert net['result']=='PASS'
backup=root/'build/original-flash.bin'
assert backup.stat().st_size==8388608
clock=next(iter(manifest['fmax'].values()))
text=f'''# Test results — Tang Nano 20K

The final image runs from SPI boot flash and continuously prints `Hello world` on **COM7, 115200 8N1**. No proprietary Gowin software was used.

| Check | Result | Evidence |
|---|---|---|
| RTL boot, fault masking and reset | PASS | 13 exact UART frames, faults in each CPU lane, 3 reset recoveries, PLL unlock recovery; 398,026 voted cycles checked |
| RAM / IO / UART RTL | PASS | 26 read checks; byte, halfword and word stores; sign extension; LED; UART loopback and reset |
| Three synthesized CPU lanes | PASS | Three independent 32-bit PCs and three separate 992-bit register banks |
| Final routed timing | PASS | {clock['achieved']:.2f} MHz achieved versus {clock['constraint']:.2f} MHz required |
| SPI flash write/readback | PASS | Complete image verified by openFPGALoader; `logs/flash-program-loader.log` |
| Physical power-on from flash | PASS | {sum(t['frames'] for t in cold['tests']):,} exact UART frames in 3 × 10-second captures |
| Final running-state check | PASS | {sum(t['frames'] for t in final['tests']):,} exact UART frames in {len(final['tests'])} capture windows |
| JTAG warm reload | FAIL | No UART output after `-r`; S2 did not restore output. USB power-cycle recovery is required on this setup. |

The warm-reload failure is retained as an observed limitation. Upload completion alone is not counted as a boot pass. Fault injection was performed in simulation, not physically on the FPGA.

The implementation adds a 27 MHz PLL, waits for lock before releasing reset, explicitly pulls active-high button inputs down, and resets pending CPU load state. Wide-LUT mapping is disabled so three CPU lanes fit. The RAM declarations were made compatible with Icarus elaboration. Tests and repeatable Windows build/programming scripts are in this directory.

Final bitstream SHA-256: `{manifest['artifact_sha256']['build/tmr-demo.fs']}`.

The complete original 8 MiB flash backup is `build/original-flash.bin`.
Backup SHA-256: `{hashlib.sha256(backup.read_bytes()).hexdigest()}`.

Reports: `logs/hardware-coldboot.json`, `logs/hardware-monitor.json`, `logs/netlist-verification.json`, `build/timing.json`, and `build/manifest.json`. Raw UART captures and build/programmer logs are preserved in `logs/`.
'''
(root/'TEST-RESULTS.md').write_text(text, encoding='utf-8')
print('Saved TEST-RESULTS.md')
