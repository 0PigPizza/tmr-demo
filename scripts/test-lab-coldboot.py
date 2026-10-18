"""Check a user power-cycled board without programming or resetting the FPGA."""
import hashlib
import json
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

from lab_vectors import check, vectors


def api(path, data=None):
    request = urllib.request.Request(
        'http://127.0.0.1:8765/api/' + path,
        data=json.dumps(data).encode() if data is not None else None,
        headers={'Content-Type': 'application/json'} if data is not None else {})
    with urllib.request.urlopen(request) as reply:
        return json.load(reply)


report = dict(time=datetime.now(timezone.utc).isoformat(),
              source='REAL FPGA after user-confirmed USB power cycle; no programming',
              usb_arrival=json.loads(Path('logs/lab-coldboot-usb.json').read_text(encoding='utf-8-sig')),
              bitstream_sha256=hashlib.sha256(Path('build/tmr-demo.fs').read_bytes()).hexdigest(),
              tests=[], result='RUNNING')
start = time.monotonic()
try:
    ports = api('ports')
    # The same physical board's UART is interface B.
    candidates = ports if isinstance(ports, list) else ports['ports']
    port = next(p['port'] for p in candidates if p['preferred'])
    connection = report['connection'] = api('connect', dict(port=port))
    assert connection['connected'], connection
    assert connection['firmware']['firmware'] == 'tmr-lab-c-v2', connection
    assert connection['firmware']['protocol'] == 2, connection
    sample = 0
    for index, case in enumerate(vectors(full=True), 1):
        record = dict(case=index, request=case, **{'pass': False})
        report['tests'].append(record)
        response = record['response'] = api('calc', case)
        check(case, response['fpga'])
        if response['fpga']['type'] == 'result':
            sample += 1
            assert response['fpga']['samples'] == sample, response
        record['pass'] = True
        if index % 64 == 0:
            print(f'Cold boot: {index} requests passed', flush=True)
    clean = dict(op='add', a=7, b=5, fault_lanes=0, bit=0)
    report['recovery'] = api('calc', clean)
    check(clean, report['recovery']['fpga'])
    report['clear'] = api('reset', {})
    report['reset_recovery'] = api('calc', clean)
    check(clean, report['reset_recovery']['fpga'])
    assert report['reset_recovery']['fpga']['samples'] == 1
    report['result'] = 'PASS'
    print(f"COLD_BOOT_PASS: {len(report['tests'])} requests + recovery/reset checks", flush=True)
except Exception as exc:
    report['result'] = 'FAIL'
    report['error'] = repr(exc)
    raise
finally:
    report['seconds'] = round(time.monotonic() - start, 2)
    Path('logs/lab-coldboot.json').write_text(json.dumps(report, indent=2))
