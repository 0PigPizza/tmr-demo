"""API/transport checks. Fake serial here tests failures, never counts as hardware."""
import importlib.util
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

spec=importlib.util.spec_from_file_location('lab_server',Path(__file__).resolve().parents[1]/'server.py')
server=importlib.util.module_from_spec(spec); spec.loader.exec_module(server)
from lab_vectors import reference, vectors, check

class Tests(unittest.TestCase):
    def test_validation(self):
        good=dict(op='add',a=-2147483648,b=2147483647,fault_lanes=7,bit=31)
        self.assertEqual(server.validate(good),good)
        for field,value in [('a',True),('a',2**31),('a',-2**31-1),('b',1.5),
                            ('bit',32),('bit',-1),('fault_lanes',8),('op','exec')]:
            with self.subTest(field=field,value=value),self.assertRaises(ValueError):
                server.validate(dict(good,**{field:value}))
        for payload in (None,[],{},'test'):
            with self.assertRaises(ValueError): server.validate(payload)

    def test_reference(self):
        for op,a,b,expected in [('add',2**31-1,1,0x80000000),('sub',-2**31,1,0x7fffffff),
             ('mul',-123,456,0xffff24e8),('div',-100,7,0xfffffff2),('div',-2**31,-1,0x80000000),
             ('div',-1,2,0)]: self.assertEqual(reference(op,a,b),expected)
        with self.assertRaises(ZeroDivisionError): reference('div',1,0)

    def test_disconnected_never_returns_fake_result(self):
        bridge=server.Bridge()
        with self.assertRaises(ConnectionError): bridge.calc(vectors()[0])

    def test_request_id_and_stale_frames(self):
        bridge=server.Bridge(); bridge.event=lambda *a,**k:None
        bridge.incoming.put(dict(type='result',id=5,stale=True))
        class Fake:
            is_open=True
            def write(self,data):
                bridge.acks.put(data[0])
                if data==b'\n':
                    bridge.incoming.put(dict(type='result',id=4))
                    bridge.incoming.put(dict(type='result',id=5,correct=True))
            def flush(self): pass
        bridge.device=Fake()
        self.assertEqual(bridge.exchange('CALC\n','result',5),dict(type='result',id=5,correct=True))

    def test_timeout(self):
        bridge=server.Bridge(); bridge.event=lambda *a,**k:None
        class Silent:
            is_open=True
            def write(self,data): pass
            def flush(self): pass
        bridge.device=Silent()
        with self.assertRaises(TimeoutError): bridge.exchange('INFO\n','ready',timeout=.01)

    def test_byte_mismatch_marks_connection_unhealthy(self):
        bridge=server.Bridge(); bridge.event=lambda *a,**k:None
        class Corrupt:
            is_open=True
            port='TEST'
            def write(self,data): bridge.acks.put(data[0]^128)
            def flush(self): pass
        bridge.device=Corrupt();bridge.info={'firmware':'test'}
        with self.assertRaises(ConnectionError): bridge.exchange('INFO\n','ready')
        self.assertFalse(bridge.status()['connected'])
        self.assertIn('byte mismatch',bridge.error)

    def test_suite_coverage(self):
        cases=vectors(full=True)
        self.assertEqual(len(cases),192)
        self.assertEqual({(c['fault_lanes'],c['bit']) for c in cases if c['fault_lanes'] in (1,2,4)},
                         {(lane,bit) for lane in (1,2,4) for bit in range(32)})

if __name__=='__main__': unittest.main(verbosity=2)
