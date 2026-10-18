"""Exercise the actual loopback HTTP handler, with no serial device attached."""
import json
import threading
import unittest
import urllib.request
import urllib.error
from test_server import server

class HTTPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.http=server.LocalServer(('127.0.0.1',0),server.Handler)
        cls.url=f'http://127.0.0.1:{cls.http.server_port}'
        cls.thread=threading.Thread(target=cls.http.serve_forever,daemon=True);cls.thread.start()
    @classmethod
    def tearDownClass(cls):
        cls.http.shutdown();cls.http.server_close();cls.thread.join()
    def request(self,path,data=None,headers=None):
        headers=dict(headers or {})
        if data is not None: headers['Content-Type']='application/json'
        req=urllib.request.Request(self.url+path,data=json.dumps(data).encode() if data is not None else None,headers=headers)
        try:
            with urllib.request.urlopen(req) as reply: return reply.status,reply.read()
        except urllib.error.HTTPError as exc: return exc.code,exc.read()
    def test_assets(self):
        for path in ('/','/app.js','/style.css'):
            status,body=self.request(path);self.assertEqual(status,200);self.assertGreater(len(body),100)
        self.assertEqual(self.request('/../server.py')[0],404)
        self.assertEqual(self.request('/missing')[0],404)
    def test_status(self):
        status,body=self.request('/api/status');self.assertEqual(status,200)
        self.assertFalse(json.loads(body)['connected'])
        self.assertEqual(len(json.loads(self.request('/api/vectors')[1])),192)
    def test_disconnected_and_invalid(self):
        self.assertEqual(self.request('/api/calc',dict(op='add',a=1,b=2,fault_lanes=0,bit=0))[0],503)
        self.assertEqual(self.request('/api/calc',dict(op='add',a=2**32,b=2,fault_lanes=0,bit=0))[0],400)
        self.assertEqual(self.request('/api/connect',dict(port='DOES-NOT-EXIST'))[0],400)
        self.assertEqual(self.request('/api/unknown',{})[0],404)
    def test_cross_origin_denied(self):
        self.assertEqual(self.request('/api/status',headers={'Origin':'https://example.com'})[0],403)
        self.assertEqual(self.request('/api/status',headers={'Host':'example.com'})[0],403)
if __name__=='__main__': unittest.main(verbosity=2)
