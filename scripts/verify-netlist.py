from pathlib import Path
import collections
import hashlib
import itertools
import json

root = Path(__file__).resolve().parents[1]
module = json.loads((root / 'build/tmr-synth.json').read_text())['modules']['Top']
nets, cells = module['netnames'], module['cells']
lanes = []
for lane in range(3):
    prefix = f'soc.cpu_lane[{lane}].cpu.'
    pcs = {x for x in nets[prefix + 'pc']['bits'] if isinstance(x, int)}
    regs = set()
    for register in range(1, 32):
        regs.update(x for x in nets[prefix + f'regs.mem[{register}]']['bits'] if isinstance(x, int))
    flops = sum(v['type'].startswith('DFF') for k, v in cells.items() if k.startswith(prefix))
    assert len(pcs) >= 30, f'Lane {lane} PC optimized away'
    assert len(regs) >= 31 * 32, f'Lane {lane} register bank optimized away'
    assert flops >= 1000, f'Lane {lane} state missing'
    lanes.append({'lane': lane, 'pc_bits': len(pcs), 'register_bits': len(regs), 'flops': flops,
                  '_state': pcs | regs})
for a, b in itertools.combinations(lanes, 2):
    assert not a['_state'] & b['_state'], f'CPU lanes {a["lane"]} and {b["lane"]} share PC/register state'
for lane in lanes:
    del lane['_state']
report = {'result': 'PASS', 'lanes': lanes, 'cell_types': dict(collections.Counter(v['type'] for v in cells.values()))}
(root / 'logs/netlist-verification.json').write_text(json.dumps(report, indent=2))
print('NETLIST_PASS: three independent PCs and 31 x 32-bit register banks')
