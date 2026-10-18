#!/bin/python3
# generates configuration files for Verilog source and 'os'

import configuration as cfg

if cfg.CPU_CORE_COUNT != 3:
    raise ValueError('The majority voter requires exactly 3 CPU cores')

# calculate memory addresses based on RAM_ADDR_WIDTH
# subtract 4 to get the top address for the stack (skipping LEDS and UART)
top_address = hex(2**cfg.RAM_ADDR_WIDTH - 4)

with open('os/os_start.S', 'w') as file:
    file.write('# generated - do not edit\n')
    file.write('.global _start\n')
    file.write('_start:\n')
    file.write('    li sp, {}\n'.format(hex(2**(cfg.RAM_ADDR_WIDTH+2) - 256)))
    file.write('    jal ra, run\n')

with open('os/os_config.h', 'w') as file:
    file.write('// generated - do not edit\n')
    file.write('#define TMR_BASE {}u\n'.format(hex(2**(cfg.RAM_ADDR_WIDTH+2) - 256)))
    file.write('#define SYSTEM_CLOCK_FREQ {}u\n'.format(cfg.SYSTEM_CLOCK_FREQ))
    file.write('#define UART_BAUD_RATE {}u\n'.format(cfg.UART_BAUD_RATE))
    file.write(
        'volatile unsigned char *leds = (unsigned char *){};\n'.format(hex(2**(cfg.RAM_ADDR_WIDTH+2) - 1)))
    file.write(
        'volatile unsigned char *uart_out = (unsigned char *){};\n'.format(hex(2**(cfg.RAM_ADDR_WIDTH+2) - 2)))
    file.write(
        'volatile unsigned char *uart_in = (unsigned char *){};\n'.format(hex(2**(cfg.RAM_ADDR_WIDTH+2) - 3)))

with open('src/Configuration.v', 'w') as file:
    file.write('// generated - do not edit\n')
    # Gowin resolves $readmemh paths from the project directory, not from
    # src/. Keep this relative to the project root so synthesis receives the
    # built os/os.mem image instead of silently using an uninitialised pROM.
    file.write('`define RAM_FILE \"{}\"\n'.format(cfg.RAM_FILE))
    file.write('`define RAM_ADDR_WIDTH {}\n'.format(cfg.RAM_ADDR_WIDTH))
    file.write('`define UART_BAUD_RATE {}\n'.format(cfg.UART_BAUD_RATE))
    file.write('`define SYSTEM_CLOCK_FREQ {}\n'.format(cfg.SYSTEM_CLOCK_FREQ))
    file.write('`define CPU_CORE_COUNT {}\n'.format(cfg.CPU_CORE_COUNT))

print("generated: src/Configuration.v, os/os_config.h, os/os_start.S")
