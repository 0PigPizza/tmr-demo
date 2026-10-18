"""Independent reference and reproducible serial test vectors (no FPGA emulation)."""
import json
from pathlib import Path

MASK = 0xffffffff
def signed(n):
    n &= MASK
    return n - (1 << 32) if n & (1 << 31) else n

def reference(op, a, b):
    if op == 'add': n = a + b
    elif op == 'sub': n = a - b
    elif op == 'mul': n = a * b
    elif op == 'div':
        if b == 0: raise ZeroDivisionError('division_by_zero')
        n = (abs(a) // abs(b)) * (-1 if (a < 0) != (b < 0) else 1)
    else: raise ValueError('invalid_operation')
    return n & MASK

def vectors(full=False):
    cases = [dict(op=op, a=a, b=b, fault_lanes=0, bit=0) for op,a,b in [
        ('add',7,5), ('sub',7,12), ('mul',-123,456), ('div',-100,7),
        ('add',2147483647,1), ('sub',-2147483648,1),
        ('mul',2147483647,2147483647), ('div',-2147483648,-1),
        ('div',-2147483648,1), ('div',1,-2147483648),
        ('div',0,7), ('div',7,0)]]
    for lanes,bit in [(1,0),(2,17),(4,31),(3,5),(5,31),(6,0),(7,23),(0,31)]:
        cases.append(dict(op='add',a=12345,b=-678,fault_lanes=lanes,bit=bit))
    if full:
        for lane in range(3):
            for bit in range(32):
                cases.append(dict(op=['add','sub','mul','div'][bit%4],a=-123456789,b=37,
                                  fault_lanes=1<<lane,bit=bit))
        for lanes in (3,5,6,7):
            for bit in (0,15,31):
                cases.append(dict(op='mul',a=-65537,b=65539,fault_lanes=lanes,bit=bit))
        import random
        rng=random.Random(20261018)
        edges=[(0,0),(0,0),(0,-2**31),(0,-1),(-1,1),(-1,-1),(-2**31,-1),(-2**31,-2**31)]
        for i in range(64):
            a,b=edges[i] if i<len(edges) else (rng.randint(-2**31,2**31-1),rng.randint(-2**31,2**31-1))
            cases.append(dict(op=['add','sub','mul','div'][i%4],a=a,b=b,fault_lanes=i%8,bit=i%32))
    return cases

def wire_command(case, request_id):
    return 'CALC %d %s %08x %08x %d %d\n' % (request_id,case['op'],case['a']&MASK,
        case['b']&MASK,case['fault_lanes'],case['bit'])

def check(case, response):
    if case['op']=='div' and case['b']==0:
        assert response.get('type')=='error' and response.get('error')=='division_by_zero', response
        return
    expected=reference(case['op'],case['a'],case['b'])
    lanes=[expected ^ ((1<<case['bit']) if case['fault_lanes'] & (1<<i) else 0) for i in range(3)]
    vote=(lanes[0]&lanes[1])|(lanes[0]&lanes[2])|(lanes[1]&lanes[2])
    assert response.get('type')=='result',response
    assert response['computed']==f'{expected:08x}', (case,response,'C arithmetic')
    assert response['lanes']==[f'{n:08x}' for n in lanes], (case,response,'lane injection')
    assert response['voted']==f'{vote:08x}', (case,response,'majority')
    assert response['disagreement']==sum((n!=vote)<<i for i,n in enumerate(lanes)),response
    assert response['valid']==1 and response['fault_lanes']==case['fault_lanes'] and response['bit']==case['bit'],response

if __name__=='__main__':
    import sys
    if len(sys.argv)>1:
        lines=[json.loads(line) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith('{')]
        assert lines[0]['type']=='ready',lines[:1]
        results=[r for r in lines if 1<=r.get('id',0)<=len(vectors())]
        assert len(results)==len(vectors()),(len(results),len(vectors()))
        for i,(case,result) in enumerate(zip(vectors(),results),1):
            assert result['id']==i,result
            check(case,result)
        assert lines[-1]['type']=='cleared', lines[-1]
        for request_id,error in [(900,'invalid_command'),(901,'invalid_operation'),(902,'invalid_command'),(0,'line_too_long')]:
            assert any(r.get('id')==request_id and r.get('error')==error for r in lines),(request_id,error)
        assert sum(r.get('type')=='ready' for r in lines)==2
        print(f'C_UART_SIM_PASS: {len(results)} arithmetic/fault/error vectors, 4 parser rejections, INFO resynchronization, RESET; three actual CPU cores')
    else:
        stream=''.join(wire_command(c,i) for i,c in enumerate(vectors(),1))
        stream+='CALC 900 add 00000001 00000002 0 32\n'
        stream+='CALC 901 pow 00000001 00000002 0 0\n'
        stream+='CALC 902 add 00000001 00000002 0 0 extra\n'
        stream+='X'*129+'\nINFO\nRESET\n'
        data=stream.encode()+b'\0'
        assert len(data)<=8192
        Path('build/lab-commands.hex').write_text('\n'.join(f'{b:02x}' for b in data.ljust(8192,b'\0')))
        Path('build/lab-vectors.json').write_text(json.dumps(vectors(),indent=2))
