"""Apply button electrical attributes before packing (no routing change)."""
from pathlib import Path
import json

root = Path(__file__).resolve().parents[1]
path = root / 'build/tmr-routed.json'
design = json.loads(path.read_text())
module = next(iter(design['modules'].values()))
constraints = (root / 'riscv.cst').read_text()
for port in ('sys_rst', 'btn1'):
    assert f'IO_PORT "{port}" IO_TYPE=LVCMOS33 PULL_MODE=DOWN;' in constraints
    port_bits = module['ports'][port]['bits']
    matches = [c for c in module['cells'].values() if c['type'] == 'IBUF' and c['connections'].get('I') == port_bits]
    if port == 'sys_rst':
        assert len(matches) == 1, 'Missing reset input buffer'
    for cell in matches:
        attrs = cell['attributes']
        for key in list(attrs):
            if key.startswith('&PULL_MODE=') or key in ('PULLMODE', 'PULL_MODE'):
                del attrs[key]
        attrs['&PULL_MODE=DOWN'] = '00000000000000000000000000000001'
path.write_text(json.dumps(design))
print('IO_PULLS_PASS: active-high button inputs idle low')
