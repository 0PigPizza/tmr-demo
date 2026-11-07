# Tang Nano 20K sketch platform — experimental

This project provides an Arduino-style C++ sketch environment for the Tang Nano 20K connected to the Raspberry Pi. The working copy is `/opt/tang-arduino` on the Pi. `TangCore.h` is included automatically when building a sketch; define `setup()` and `loop()` as in `examples/servo_test.cpp`.

The current FPGA design exposes pads 73–76 as four 3.3 V GPIOs plus the six onboard LEDs and two buttons. The core implements `pinMode`, `digitalWrite`, `digitalRead`, `delay`, `delayMicroseconds`, `setLeds`, and `buttonRead`. It is an early prototype, not a complete Arduino core: hardware PWM, SPI, I2C, analog I/O, SD, HDMI, and other board features are not yet supported. The board has no general-purpose built-in ADC. GPIO output on pad 73 and the LED test were observed on the physical board; GPIO inputs, the other pads, and buttons still need hardware testing. `delay` uses timer 0 and blocks.

## SG90 test

`libraries/Servo/Servo.h` is a small, blocking software-timed driver. `write()` selects an angle, and `writeMicroseconds()` accepts 1000–2000 microseconds. Call `refresh()` repeatedly: each call emits one pulse and blocks for roughly 20 ms. It does not generate pulses in the background, so long operations between calls can affect servo behavior. `examples/servo_test.cpp` commands 60 degrees and blinks LED 0 once per second. The connected servo turned continuously during this test. The order was subsequently identified as the 360-degree variant, so this is consistent with a continuous-rotation servo rather than evidence of position control. Actual pulse timing has not been measured. The test command remains disabled until a positional servo is installed and tested.

The servo signal is connected to FPGA pad 73. Servo red goes to the Tang 5 V pin, and brown goes to GND. Servo power shares the Pi USB supply; startup or stall spikes can cause resets. A 5 V-powered SG90 may or may not recognize the FPGA's 3.3 V signal; a suitable level buffer may be needed for some variants.

## Servo test is disabled

On the Pi, run:

```sh
/opt/tang-arduino/run-servo-test
```

The reload command is disabled pending diagnosis of the continuous movement. Do not load the servo test image until the cause is understood.

The serial upload console did not respond during initial testing. The working test instead embeds the compiled sketch in the FPGA image; changing a sketch requires rebuilding that image. The general build and upload workflow is not finished yet. `base_soc.py` is derived from the BSD-licensed LiteX Boards target. It uses the board's 27 MHz clock directly.

## Preserved FPGA images

The compressed SRAM bitstreams in `artifacts/` preserve the exact images used during the session. They are generated binary artifacts, not a substitute for a reproducible build. None has been written to nonvolatile flash.

- `litex-bios-sram.fs.gz`: the BIOS/GPIO design, loaded after stopping the servo. The USB serial boot console did not respond during testing.
- `servo-center-sram.fs.gz`: commands the presumed midpoint; physical position was not verified.
- `servo-60deg-sram.fs.gz`: commands 60 degrees and blinks an LED. The observed 360-degree servo spun continuously. Loading either servo image can immediately move a connected servo.

Hashes of compressed artifacts:

```text
ad25c61850768152330955d1134e483e3ef3bafab4e1cb6059c74a6c06842eb2  litex-bios-sram.fs.gz
2542d177cd0dc53026b623723cfff398cdb1307c8e361290889d5b1f09b3e9c5  servo-60deg-sram.fs.gz
7b193270955dab0909220f827a5cb51c3916dfcb47f5fd8fce526e82a0e288da  servo-center-sram.fs.gz
```

## Build status

The Pi has a development environment at `/opt/tang-arduino/venv`. The tested environment used Debian 13 arm64, Yosys 0.52, GCC RISC-V 14.2.0, LiteX 2024.12, LiteX Boards 2023.12, LiteDRAM 2024.12, Migen 0.10.0, Apicula 0.32, and YoWASP nextpnr-himbaechel-gowin 0.11.1.0.post826. The image was synthesized on the Pi and routed/packed on the development computer. The selected routing reported maximum clock frequency 122.47 MHz; the board clock is 27 MHz. The 60-degree image reused the same routing after comparing the synthesized designs and verifying that only ROM initialization values differed.

With the Pi's existing generated build environment, a ROM-linked sketch can be cross-compiled with:

```sh
cd /opt/tang-arduino
PATH=/opt/tang-arduino/venv/bin:$PATH make SKETCH=examples/servo_test.cpp
```

This produces `sketch.bin`; it does not create or load an FPGA image. A new sketch requires a new image. The full clean-install, build, routing and upload workflow still needs to be made reproducible before it is suitable for regular use.

A host-side check exercises pulse calculations with mocked GPIO and timer functions:

```sh
g++ -std=c++11 -Wall -Wextra -Werror -Itests -Ilibraries/Servo tests/servo_test.cpp -o /tmp/tang-servo-check
/tmp/tang-servo-check
```

This check does not measure the physical PWM waveform.
