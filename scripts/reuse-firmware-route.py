"""Reuse placement only when the entire synthesized circuit is identical.

Only SP/SPX9 initial contents may differ. Connections, cell types, every other
parameter, and all nets/ports must match exactly. Any mismatch requires P&R.
"""
import copy
import hashlib
import json
import shutil
from pathlib import Path

cache=Path('build/route-cache')
manifest=json.loads((cache/'manifest.json').read_text())
for filename,key in [('synth.json','build/tmr-synth.json'),('routed.json','build/tmr-routed.json'),('timing.json','build/timing.json')]:
    assert hashlib.sha256((cache/filename).read_bytes()).hexdigest()==manifest['artifact_sha256'][key],f'Unverified cache: {filename}'
old=json.loads((cache/'synth.json').read_text())
new=json.loads(Path('build/tmr-synth.json').read_text())
def topology(design):
    design=copy.deepcopy(design)
    top=design['modules']['Top']
    referenced={c['type'] for c in top['cells'].values() if c['type']!='$scopeinfo'}
    # Yosys retains unused $paramod blackboxes whose names hash the old ROM
    # contents. They are not referenced by the flattened physical circuit.
    library={name:design['modules'][name] for name in referenced}
    assert all(int(m['attributes'].get('blackbox','0'),2)==1 for m in library.values())
    for cell in top['cells'].values():
        if cell['type'] in ('SP','SPX9'):
            cell['parameters']={k:v for k,v in cell['parameters'].items() if not k.startswith('INIT_RAM_')}
    return dict(top=top,referenced_primitive_definitions=library)
assert topology(old)==topology(new),'Circuit changed: run full place/route'
routed=json.loads((cache/'routed.json').read_text())
cells=routed['modules']['top']['cells']
updated=0
for name,cell in new['modules']['Top']['cells'].items():
    if cell['type'] in ('SP','SPX9'):
        assert name in cells and cells[name]['type']=='SP',name
        # nextpnr uses SP for both SP and SPX9; BIT_WIDTH retains x9 mode.
        # Require an unchanged, one-to-one initializer representation.
        previous=old['modules']['Top']['cells'][name]['parameters']
        for key,value in cell['parameters'].items():
            if key.startswith('INIT_RAM_'):
                assert cells[name]['parameters'][key]==previous[key],name+'/'+key
                cells[name]['parameters'][key]=value
                updated+=1
Path('build/tmr-routed.json').write_text(json.dumps(routed))
shutil.copyfile(cache/'timing.json','build/timing.json')
Path('logs/firmware-route-reuse.json').write_text(json.dumps(dict(result='PASS',
    comparison='Entire synthesized design equal except SP/SPX9 INIT_RAM parameters',
    updated_parameters=updated,verified_cache_manifest=manifest['created_utc']),indent=2))
print(f'ROUTE_REUSE_PASS: exact circuit equality; {updated} BRAM initialization parameters updated')
