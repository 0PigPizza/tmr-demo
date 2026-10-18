"""Loopback-only website + real serial transport. No simulated hardware responses."""
import argparse
import json
import mimetypes
import queue
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

import serial
from serial.tools import list_ports

ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT.parent/'scripts'))
sys.path.insert(0,str(ROOT.parent))
import configuration as config
from lab_vectors import reference, signed, wire_command, vectors

def validate(payload):
    if not isinstance(payload,dict): raise ValueError('Expected a JSON object')
    if payload.get('op') not in ('add','sub','mul','div'): raise ValueError('Choose add, sub, mul or div')
    for key in ('a','b'):
        if type(payload.get(key)) is not int or not -2**31<=payload[key]<2**31:
            raise ValueError(f'{key.upper()} must be a signed 32-bit integer')
    for key,maximum in (('fault_lanes',7),('bit',31)):
        if type(payload.get(key)) is not int or not 0<=payload[key]<=maximum:
            raise ValueError(f'Invalid {key}')
    return {key:payload[key] for key in ('op','a','b','fault_lanes','bit')}

class Bridge:
    def __init__(self):
        self.lock=threading.Lock()
        self.device=None
        self.reader=None
        self.incoming=queue.Queue()
        self.acks=queue.Queue()
        self.info=None
        self.error=None
        self.request_id=0
        self.log_lock=threading.Lock()

    def event(self,kind,**fields):
        record=dict(time=datetime.now(timezone.utc).isoformat(),kind=kind,**fields)
        with self.log_lock:
            (ROOT/'logs').mkdir(exist_ok=True)
            with (ROOT/'logs'/'events.jsonl').open('a',encoding='utf-8') as out:
                out.write(json.dumps(record)+'\n')

    def ports(self):
        return [dict(port=p.device,description=p.description,serial=p.serial_number,
                     preferred=p.vid==0x0403 and p.pid==0x6010 and (p.serial_number or '').endswith('B'))
                for p in list_ports.comports()]

    def status(self):
        return dict(connected=bool(self.device and self.device.is_open and self.info and not self.error),
                    port=self.device.port if self.device else None,firmware=self.info,error=self.error,
                    baud=config.UART_BAUD_RATE)

    def close(self):
        dev=self.device
        self.device=None
        self.info=None
        self.error=None
        if dev:
            dev.close()
        if self.reader and self.reader is not threading.current_thread(): self.reader.join(1)
        self.reader=None

    def read(self,dev):
        buffer=b''
        try:
            while self.device is dev and dev.is_open:
                chunk=dev.read(dev.in_waiting or 1)
                if not chunk: continue
                buffer+=chunk
                if len(buffer)>8192: raise ValueError('Overlong serial frame')
                while b'\n' in buffer:
                    line,buffer=buffer.split(b'\n',1)
                    decoded=line.decode('ascii',errors='replace').strip()
                    self.event('rx',line=decoded)
                    if len(decoded)==3 and decoded.startswith('@'):
                        try: self.acks.put(int(decoded[1:],16))
                        except ValueError: pass
                        continue
                    try: result=json.loads(decoded)
                    except ValueError: continue
                    if isinstance(result,dict): self.incoming.put(result)
        except (OSError,serial.SerialException,ValueError) as exc:
            if self.device is dev:
                self.error=f'Serial disconnected: {exc}'
                self.event('serial_error',error=self.error)

    def exchange(self,command,expected,request_id=None,timeout=5):
        if not self.device or not self.device.is_open: raise ConnectionError('Connect the FPGA first')
        while not self.incoming.empty(): self.incoming.get_nowait()
        while not self.acks.empty(): self.acks.get_nowait()
        self.event('tx',line=command.rstrip())
        deadline=time.monotonic()+timeout
        for value in command.encode('ascii'):
            self.device.write(bytes([value])); self.device.flush()
            try: echoed=self.acks.get(timeout=min(1,max(.001,deadline-time.monotonic())))
            except queue.Empty:
                self.error='No byte acknowledgment. Check that TMR Lab C v2 is loaded and reset the board.'
                raise TimeoutError(self.error)
            if echoed!=value:
                self.error=f'Serial byte mismatch: sent {value:02x}, received {echoed:02x}'
                raise ConnectionError(self.error)
        while time.monotonic()<deadline:
            if self.error: raise ConnectionError(self.error)
            try: response=self.incoming.get(timeout=min(.1,max(.001,deadline-time.monotonic())))
            except queue.Empty: continue
            if request_id is not None and response.get('id')==request_id: return response
            if request_id is None and response.get('type')==expected: return response
        self.error='No firmware reply. Check USB power and that the TMR Lab C bitstream is loaded.'
        raise TimeoutError(self.error)

    def connect(self,port):
        if port not in [p['port'] for p in self.ports()]: raise ValueError('Serial port is not available; refresh ports')
        with self.lock:
            self.close(); self.error=None
            try:
                dev=serial.Serial(port=None,baudrate=config.UART_BAUD_RATE,timeout=.1,write_timeout=2)
                dev.dtr=False; dev.rts=False; dev.port=port; dev.open()
                self.device=dev
                self.reader=threading.Thread(target=self.read,args=(dev,),daemon=True)
                self.reader.start()
                # Drain a partial boot frame/legacy output before querying protocol.
                time.sleep(.15)
                response=self.exchange('INFO\n','ready')
                if response.get('protocol')!=2 or response.get('firmware')!='tmr-lab-c-v2' or response.get('cores')!=3:
                    raise ValueError('Unexpected firmware; load TMR Lab C v2')
                self.info=response
                self.event('connected',port=port,firmware=response)
                return self.status()
            except Exception:
                self.close()
                raise

    def calc(self,payload):
        case=validate(payload)
        with self.lock:
            if not self.status()['connected']: raise ConnectionError('Connect the FPGA first')
            self.request_id=self.request_id%999999998+1
            result=self.exchange(wire_command(case,self.request_id),'result',self.request_id)
            if result.get('type')=='error':
                if result.get('error')=='division_by_zero': return dict(request=case,fpga=result,expected=None,verdict='division_by_zero')
                raise ValueError(f"FPGA rejected command: {result.get('error')}")
            try:
                assert result['op']==case['op'] and result['fault_lanes']==case['fault_lanes'] and result['bit']==case['bit']
                assert result['valid']==1 and len(result['lanes'])==3
                for word in [result['computed'],result['voted']]+result['lanes']:
                    assert isinstance(word,str) and len(word)==8 and 0<=int(word,16)<=0xffffffff
            except (KeyError,TypeError,ValueError,AssertionError): raise ValueError('Invalid FPGA telemetry frame')
            expected=reference(case['op'],case['a'],case['b'])
            voted=int(result['voted'],16)
            if voted!=expected: verdict='majority_wrong' if result['disagreement'] else 'all_agree_wrong'
            elif result['disagreement']: verdict='fault_masked'
            else: verdict='correct'
            response=dict(request=case,fpga=result,expected=f'{expected:08x}',expected_signed=signed(expected),
                          voted_signed=signed(voted),verdict=verdict)
            self.event('result',**response)
            return response

    def reset(self):
        with self.lock:
            if not self.status()['connected']: raise ConnectionError('Connect the FPGA first')
            return self.exchange('RESET\n','cleared')

bridge=Bridge()

class LocalServer(ThreadingHTTPServer):
    def shutdown_request(self,request):
        # The pinned OSS CAD Python socket runtime omits socket.shutdown.
        # Responses have a length and HTTP/1.0 closes each completed request.
        request.close()

class Handler(BaseHTTPRequestHandler):
    def allowed(self):
        host=self.headers.get('Host','')
        valid={f'127.0.0.1:{self.server.server_port}',f'localhost:{self.server.server_port}'}
        origin=self.headers.get('Origin')
        return host in valid and (not origin or origin in {'http://'+v for v in valid})

    def reply(self,status,payload):
        body=json.dumps(payload).encode()
        self.send_response(status); self.send_header('Content-Type','application/json')
        self.send_header('Content-Length',str(len(body))); self.send_header('Cache-Control','no-store')
        self.end_headers(); self.wfile.write(body)

    def do_GET(self):
        if not self.allowed(): return self.reply(403,dict(error='Local requests only'))
        path=urlsplit(self.path).path
        if path=='/api/status': return self.reply(200,bridge.status())
        if path=='/api/ports': return self.reply(200,bridge.ports())
        if path=='/api/vectors': return self.reply(200,vectors(full=True))
        if path.startswith('/api/'): return self.reply(404,dict(error='Unknown endpoint'))
        target=ROOT/'dist'/('index.html' if path=='/' else path.lstrip('/'))
        if not target.is_file(): return self.reply(404,dict(error='Not found'))
        target=target.resolve()
        if not target.is_relative_to((ROOT/'dist').resolve()):
            return self.reply(404,dict(error='Not found'))
        body=target.read_bytes()
        self.send_response(200); self.send_header('Content-Type',mimetypes.guess_type(str(target))[0] or 'application/octet-stream')
        self.send_header('Content-Length',str(len(body))); self.send_header('Cache-Control','no-store')
        self.end_headers(); self.wfile.write(body)

    def do_POST(self):
        if not self.allowed(): return self.reply(403,dict(error='Local requests only'))
        try:
            size=int(self.headers.get('Content-Length','0'))
            if not 0<size<=4096: raise ValueError('Invalid body length')
            if self.headers.get('Content-Type','').split(';')[0]!='application/json': raise ValueError('Expected application/json')
            payload=json.loads(self.rfile.read(size))
            path=urlsplit(self.path).path
            if path=='/api/connect': result=bridge.connect(payload.get('port'))
            elif path=='/api/disconnect':
                with bridge.lock: bridge.close()
                result=bridge.status()
            elif path=='/api/calc': result=bridge.calc(payload)
            elif path=='/api/reset': result=bridge.reset()
            else: return self.reply(404,dict(error='Unknown endpoint'))
            self.reply(200,result)
        except (ValueError,TypeError,AttributeError) as exc: self.reply(400,dict(error=str(exc)))
        except (ConnectionError,TimeoutError,serial.SerialException,OSError) as exc: self.reply(503,dict(error=str(exc)))

    def log_message(self,fmt,*args):
        # Wire evidence is recorded separately; keep the local console compact.
        if args and str(args[1]) not in ('200','304'): super().log_message(fmt,*args)

if __name__=='__main__':
    parser=argparse.ArgumentParser(); parser.add_argument('--port',type=int,default=8765)
    args=parser.parse_args()
    server=LocalServer(('127.0.0.1',args.port),Handler)
    print(f'TMR Lab: http://127.0.0.1:{args.port}',flush=True)
    try: server.serve_forever()
    except KeyboardInterrupt: pass
    finally: server.server_close(); bridge.close()
