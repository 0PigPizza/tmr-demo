"""Exercise the real board through the exact HTTP API used by the website."""
import argparse
import json
import time
import urllib.request
import urllib.error
from datetime import datetime,timezone
from pathlib import Path
from lab_vectors import vectors,check

parser=argparse.ArgumentParser()
parser.add_argument('--port',default='COM7')
parser.add_argument('--url',default='http://127.0.0.1:8765')
parser.add_argument('--repeat',type=int,default=3)
args=parser.parse_args()
if args.repeat<1: parser.error('--repeat must be at least one')
def api(path,data=None):
    request=urllib.request.Request(args.url+'/api/'+path,
        data=json.dumps(data).encode() if data is not None else None,
        headers={'Content-Type':'application/json'} if data is not None else {})
    # This pinned MinGW Python cannot connect sockets with a nonzero timeout
    # on Windows (WSAEWOULDBLOCK). Local server serial requests are bounded.
    try:
        with urllib.request.urlopen(request) as reply: return json.load(reply)
    except urllib.error.HTTPError as exc:
        raise RuntimeError(exc.read().decode()) from exc

report=dict(time=datetime.now(timezone.utc).isoformat(),source='REAL FPGA via local HTTP API / USB serial',
            tests=[],result='RUNNING')
target=Path('logs/lab-hardware.json')
try:
    status=api('status')
    if not status['connected']: status=api('connect',dict(port=args.port))
    report['connection']=status
    api('reset',{})
    sample=0
    start=time.monotonic()
    for run in range(args.repeat):
        cases=vectors(full=True)
        if run==args.repeat-1:
            # Exhaust the physical injector's complete lane-mask/bit matrix,
            # beyond the website's shorter everyday suite.
            cases += [dict(op=['add','sub','mul','div'][bit%4],a=-123456789,b=37,
                           fault_lanes=lanes,bit=bit) for lanes in range(8) for bit in range(32)]
        for index,case in enumerate(cases,1):
            before=time.monotonic()
            record=dict(round=run+1,case=index,request=case,**{'pass':False})
            report['tests'].append(record)
            response=api('calc',case)
            record['response']=response
            check(case,response['fpga'])
            if response['fpga']['type']=='result':
                sample+=1
                assert response['fpga']['samples']==sample,response
            record.update(milliseconds=round((time.monotonic()-before)*1000,2),**{'pass':True})
            if index%64==0: print(f"Hardware: {len(report['tests'])} checked requests",flush=True)
        print(f'Hardware round {run+1}: {index}/{index} passed',flush=True)
    # A clean operation must recover immediately after injected faults.
    case=dict(op='add',a=7,b=5,fault_lanes=0,bit=0)
    report['recovery']=api('calc',case)
    check(case,report['recovery']['fpga'])
    api('reset',{})
    report['reset_recovery']=api('calc',case)
    check(case,report['reset_recovery']['fpga'])
    assert report['reset_recovery']['fpga']['samples']==1
    report['result']='PASS'
    report['seconds']=round(time.monotonic()-start,2)
    print(f"REAL_HARDWARE_PASS: {len(report['tests'])} checked operations + recovery/reset checks in {report['seconds']} seconds")
except Exception as exc:
    report['result']='FAIL';report['error']=str(exc)
    raise
finally:
    target.write_text(json.dumps(report,indent=2))
