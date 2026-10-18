"""Program/test this workspace's Tang Nano 20K; save every UART capture."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time
import queue
import threading
from datetime import datetime, timezone
import serial
from serial.tools import list_ports

ROOT = Path(__file__).resolve().parents[1]
WORKSPACE = ROOT.parent
LOADER = WORKSPACE / 'tools/oss-cad-suite/bin/openFPGALoader.exe'
BITSTREAM = ROOT / 'build/tmr-demo.fs'
EXPECTED = b'Hello world\r\n'

class Reader:
    """Keep the bridge draining even while the JTAG subprocess is running."""
    def __init__(self, serial_port):
        self.port = serial_port
        self.queue = queue.Queue()
        self.stop = threading.Event()
        self.error = None
        self.thread = threading.Thread(target=self.run, daemon=True)
    def run(self):
        try:
            while not self.stop.is_set():
                data = self.port.read(max(1, self.port.in_waiting))
                if data:
                    self.queue.put(data)
        except Exception as exc:
            self.error = exc
    def __enter__(self):
        self.thread.start()
        return self
    def __exit__(self, *unused):
        self.stop.set()
        self.thread.join(1)
    def clear(self):
        while True:
            try: self.queue.get_nowait()
            except queue.Empty: break
    def read(self):
        if self.error: raise self.error
        try: return self.queue.get(timeout=0.1)
        except queue.Empty: return b''

def run_loader(name, arguments):
    result = subprocess.run([str(LOADER), '-b', 'tangnano20k', '--usb-serial-num', bridge_serial,
                             '--freq', '6000000', *arguments], cwd=ROOT,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180)
    (ROOT / f'logs/{name}-loader.log').write_bytes(result.stdout)
    print(result.stdout.decode(errors='replace'), flush=True)
    if result.returncode:
        raise RuntimeError(f'{name}: openFPGALoader returned {result.returncode}')

def capture(name, seconds):
    # Discard the transition while FPGA configuration changes and UART restarts.
    time.sleep(0.25)
    stream.clear()
    data = bytearray()
    started = time.monotonic()
    deadline = started + seconds
    while time.monotonic() < deadline:
        data.extend(stream.read())
    data = bytes(data)
    (ROOT / f'logs/{name}-uart.bin').write_bytes(data)
    start = data.find(EXPECTED)
    if start < 0:
        raise AssertionError(f'{name}: no Hello world frame on {port.port}; received {len(data)} bytes')
    if start >= len(EXPECTED):
        raise AssertionError(f'{name}: unexpected bytes before the first complete frame')
    aligned = data[start:]
    full = len(aligned) // len(EXPECTED)
    if aligned != (EXPECTED * (full + 1))[:len(aligned)]:
        raise AssertionError(f'{name}: UART corruption after first complete frame')
    if full < int(seconds * 100):
        raise AssertionError(f'{name}: only {full} frames in {seconds}s')
    result = {'test': name, 'seconds': seconds, 'elapsed_seconds': time.monotonic()-started, 'frames': full, 'bytes': len(data),
              'capture_sha256': hashlib.sha256(data).hexdigest(), 'result': 'PASS'}
    print(f'HARDWARE_PASS: {name}, {full} exact frames, no corrupted bytes', flush=True)
    return result

parser = argparse.ArgumentParser()
parser.add_argument('--mode', choices=['load', 'test', 'flash', 'reload', 'monitor'], default='monitor')
parser.add_argument('--seconds', type=float, default=2)
parser.add_argument('--repeats', type=int, default=3)
parser.add_argument('--wait-for-replug', action='store_true')
args = parser.parse_args()
if args.seconds < 1 or args.repeats < 1:
    raise ValueError('Use at least one second and one repetition')
manifest = json.loads((ROOT / 'build/manifest.json').read_text())
for relative, expected_hash in {**manifest['source_sha256'], **manifest['artifact_sha256']}.items():
    if hashlib.sha256((ROOT / relative).read_bytes()).hexdigest() != expected_hash:
        raise RuntimeError(f'{relative} changed since the verified build; rebuild first')
if args.wait_for_replug:
    print('Waiting for USB disconnect and reconnect...', flush=True)
    deadline = time.monotonic() + 120
    disconnected = False
    while time.monotonic() < deadline:
        present = any(p.vid == 0x0403 and p.pid == 0x6010 for p in list_ports.comports())
        if not present:
            disconnected = True
        if disconnected and present:
            break
        time.sleep(0.05)
    else:
        raise TimeoutError('No USB reconnection within two minutes')
candidates = [p for p in list_ports.comports() if p.vid == 0x0403 and p.pid == 0x6010
              and p.serial_number and p.serial_number.endswith('B')]
if len(candidates) != 1:
    raise RuntimeError(f'Expected one FT2232 UART channel B; found {candidates}')
bridge_serial = candidates[0].serial_number[:-1]
report = {'mode': args.mode, 'started_utc': datetime.now(timezone.utc).isoformat(),
          'port': candidates[0].device, 'bridge_serial': bridge_serial,
          'bitstream_sha256': hashlib.sha256(BITSTREAM.read_bytes()).hexdigest(), 'tests': []}
with serial.Serial(candidates[0].device, 115200, timeout=0.05, write_timeout=1) as port, Reader(port) as stream:
    if args.mode == 'flash':
        backup = ROOT / 'build/original-flash.bin'
        if not backup.exists() or backup.stat().st_size != 8388608:
            run_loader('flash-detect', ['--detect', '-f'])
            # Tang Nano 20K's 64 Mbit boot flash. Keep a complete backup.
            run_loader('flash-backup', ['--dump-flash', '--file-size', '8388608', str(backup)])
            if backup.stat().st_size != 8388608:
                raise RuntimeError('Incomplete flash backup')
        report['backup_sha256'] = hashlib.sha256(backup.read_bytes()).hexdigest()
        run_loader('flash-program', ['-f', '--verify', str(BITSTREAM)])
        report['tests'].append(capture('flash-program', args.seconds))
    elif args.mode == 'test':
        for i in range(args.repeats):
            name = f'sram-boot-{i+1}'
            run_loader(name, ['-m', str(BITSTREAM)])
            report['tests'].append(capture(name, args.seconds))
    elif args.mode == 'load':
        run_loader('sram-load', ['-m', str(BITSTREAM)])
        report['tests'].append(capture('sram-load', args.seconds))
    elif args.mode == 'reload':
        for i in range(args.repeats):
            name = f'flash-reload-{i+1}'
            run_loader(name, ['-r'])
            report['tests'].append(capture(name, args.seconds))
    else:
        for i in range(args.repeats):
            report['tests'].append(capture(f'power-on-monitor-{i+1}', args.seconds))
report['result'] = 'PASS'
(ROOT / f'logs/hardware-{args.mode}.json').write_text(json.dumps(report, indent=2))
print(f'Hardware {args.mode}: PASS', flush=True)
