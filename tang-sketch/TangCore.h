#pragma once
#include <stdint.h>
#include <generated/csr.h>

// GPIO numbers are the FPGA pad numbers printed in the board pinout.
#define INPUT 0
#define OUTPUT 1
#define LOW 0
#define HIGH 1

static inline int tang_pin_index(unsigned pin) {
    switch (pin) { case 73: return 0; case 74: return 1; case 75: return 2; case 76: return 3; default: return -1; }
}
static inline void pinMode(unsigned pin, unsigned mode) {
    int bit = tang_pin_index(pin); if (bit < 0) return;
    uint32_t mask = 1u << bit, value = gpio_oe_read();
    gpio_oe_write(mode == OUTPUT ? value | mask : value & ~mask);
}
static inline void digitalWrite(unsigned pin, unsigned level) {
    int bit = tang_pin_index(pin); if (bit < 0) return;
    uint32_t mask = 1u << bit, value = gpio_out_read();
    gpio_out_write(level ? value | mask : value & ~mask);
}
static inline int digitalRead(unsigned pin) {
    int bit = tang_pin_index(pin); return bit < 0 ? LOW : (gpio_in_read() >> bit) & 1;
}
// Timer is dedicated to these blocking delays; do not reconfigure timer0.
static inline void delayMicroseconds(uint32_t us) {
    while (us) {
        uint32_t chunk = us > 100000 ? 100000 : us;
        timer0_en_write(0); timer0_reload_write(0); timer0_load_write(chunk * 27);
        timer0_en_write(1);
        do { timer0_update_value_write(1); } while (timer0_value_read());
        timer0_en_write(0); us -= chunk;
    }
}
static inline void delay(uint32_t ms) { while (ms--) delayMicroseconds(1000); }

// Onboard LEDs are active-low. Bit 0 controls LED 0; a set bit means on.
static inline void setLeds(uint32_t mask) { leds_out_write((~mask) & 0x3fu); }
// Button 0 is S1, button 1 is S2; pressed reads as HIGH.
static inline int buttonRead(unsigned button) {
    return button < 2 ? (buttons_in_read() >> button) & 1 : LOW;
}
