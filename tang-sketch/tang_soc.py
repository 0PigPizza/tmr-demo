#!/usr/bin/env python3
"""Tang Nano 20K LiteX platform prototype; GPIO pin numbers are FPGA pad numbers."""
import os
from base_soc import BaseSoC
from litex.build.generic_platform import Pins, IOStandard
from litex.soc.cores.gpio import GPIOTristate
from litex.soc.integration.builder import Builder

class TangSoC(BaseSoC):
    def __init__(self):
        super().__init__(toolchain="apicula", sys_clk_freq=27e6,
            cpu_type="vexriscv", cpu_variant="lite",
            integrated_rom_size=32768, integrated_main_ram_size=16384,
            integrated_rom_init=os.environ.get("TANG_SKETCH_ROM", []))
        self.platform.add_extension([("user_gpio", 0, Pins("73 74 75 76"), IOStandard("LVCMOS33"))])
        self.submodules.gpio = GPIOTristate(self.platform.request("user_gpio"))
        self.add_csr("gpio")

if __name__ == '__main__':
    soc = TangSoC()
    Builder(soc, compile_software=not bool(os.environ.get("TANG_SKETCH_ROM")),
            output_dir=os.environ.get("TANG_BUILD_DIR", "build"),
            csr_csv=os.path.join(os.environ.get("TANG_BUILD_DIR", "build"), "csr.csv")).build(run=os.environ.get("TANG_GENERATE_ONLY") != "1")
