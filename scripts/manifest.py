from pathlib import Path
from datetime import datetime, timezone
import hashlib
import json
import subprocess

root = Path(__file__).resolve().parents[1]
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

sources = [*root.glob('src/*.v'), root / 'configuration.py', root / 'configuration-generate.py',
           *root.glob('os/*.c'), *root.glob('os/*.h'), *root.glob('os/*.S'), root / 'os/os.mem',
           root / 'riscv.cst']
artifacts = ['build/os.elf', 'build/os.bin', 'build/tmr-synth.json',
             'build/tmr-routed.json', 'build/tmr-demo.fs', 'build/timing.json']
timing = json.loads((root / 'build/timing.json').read_text())
routed = json.loads((root / 'build/tmr-routed.json').read_text())['modules']['top']
for port in ('sys_rst', 'btn1'):
    buffers = [c for c in routed['cells'].values() if c['type'] == 'IBUF' and c['connections'].get('I') == routed['ports'][port]['bits']]
    assert len(buffers) == 1 and '&PULL_MODE=DOWN' in buffers[0]['attributes'], f'{port} must idle low'
assert sum(c['type'] == 'rPLL' for c in routed['cells'].values()) == 1, 'Missing system PLL'
pll=next(c for c in routed['cells'].values() if c['type']=='rPLL')['parameters']
assert (int(pll['IDIV_SEL'],2),int(pll['FBDIV_SEL'],2),int(pll['ODIV_SEL'],2))==(1,0,64), 'Expected 27 to 13.5 MHz PLL'
for clock, info in timing['fmax'].items():
    assert info['constraint']==13.5, 'STA must constrain the actual 13.5 MHz clock'
    assert info['achieved'] >= info['constraint'], f'Timing failed on {clock}: {info}'
report = {
    'created_utc': datetime.now(timezone.utc).isoformat(),
    'upstream_commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
    'board': 'Tang Nano 20K GW2AR-LV18QN88C8/I7',
    'toolchain': 'OSS CAD Suite 2026-10-18; xPack RISC-V GCC 15.2.0-1',
    'clock_mhz': 13.5,
    'button_pull_mode': 'DOWN',
    'synthesis_options': 'synth_gowin -top Top -family gw2a -nowidelut',
    'fmax': timing['fmax'],
    'source_sha256': {str(p.relative_to(root)).replace('\\','/'):sha(p) for p in sources},
    'artifact_sha256': {p:sha(root / p) for p in artifacts},
}
(root / 'build/manifest.json').write_text(json.dumps(report, indent=2))
print('MANIFEST_PASS: source/artifact hashes and passing routed timing recorded')
