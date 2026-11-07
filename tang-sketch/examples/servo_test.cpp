#include "Servo.h"

Servo servo;
static unsigned frame_count = 0;
static bool led_on = true;

void setup() {
    setLeds(1);
    servo.attach(73);
    servo.write(60); // Small move from the usual 90-degree midpoint.
}

void loop() {
    servo.refresh(); // Blocking: send one pulse and wait for the 20 ms period.
    if (++frame_count == 50) {
        frame_count = 0;
        led_on = !led_on;
        setLeds(led_on ? 1 : 0); // Blink once per second while pulses are sent.
    }
}
