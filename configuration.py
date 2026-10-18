#
# if file changed run `configuration-generate.py`
# if `RAM_ADDR_WIDTH` is modified recompile `os`
#
RAM_FILE = "os/os.mem" # path to initial RAM content
RAM_ADDR_WIDTH = 13    # 2^13*4 (32768) bytes per shared instruction/data RAM
SYSTEM_CLOCK_FREQ = 13_500_000  # PLL divides the onboard 27 MHz oscillator by two
UART_BAUD_RATE = 57600  # Tang Nano 20K BL616 bridge, 8 bits, 1 stop bit, no parity
CPU_CORE_COUNT = 3     # lockstep replicas; lane 0 is the shared RAM/IO owner
