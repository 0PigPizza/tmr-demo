from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import configuration as cfg

data = Path('build/os.bin').read_bytes()
size = 4 << cfg.RAM_ADDR_WIDTH
if len(data) > size - 1024:
    raise ValueError('Firmware leaves less than 1 KiB for the stack')
data = data.ljust(size, b'\0')
Path(cfg.RAM_FILE).write_text(''.join(f'{int.from_bytes(data[i:i+4], "little"):08x}\n' for i in range(0, size, 4)))
print(f'Wrote {size} byte initialized RAM image')
