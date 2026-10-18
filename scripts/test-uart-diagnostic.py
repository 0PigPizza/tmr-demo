"""Run only with tests/serial_echo.v loaded in SRAM; this is not the C demo."""
import json
import random
import time
from pathlib import Path
import serial

rng=random.Random(17)
values=list(range(256))+[rng.randrange(256) for _ in range(1000)]
report=dict(test='UART-only hardware echo, synchronized receiver',baud=57600,seed=17,
            requested=len(values),checked=0,result='RUNNING')
try:
    with serial.Serial('COM7',57600,timeout=.2) as dev:
        time.sleep(.1);dev.reset_input_buffer()
        for i,value in enumerate(values):
            dev.write(bytes([value]));dev.flush()
            actual=dev.read(1)
            if actual!=bytes([value]):
                report['failure']=dict(index=i,sent=value,received=actual.hex())
                raise AssertionError(report['failure'])
            report['checked']+=1
            if i%8==0: time.sleep((i%7)*.0004)
    report['result']='PASS'
    print(f"UART_HARDWARE_PASS: {report['checked']} exact bytes, all 256 values and 1000 seeded random bytes")
except Exception as exc:
    report['result']='FAIL';report['error']=str(exc)
    raise
finally:
    Path('logs/uart-diagnostic-hardware.json').write_text(json.dumps(report,indent=2))
