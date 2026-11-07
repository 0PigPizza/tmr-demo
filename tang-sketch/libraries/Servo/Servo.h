#pragma once
#include "TangCore.h"

// A simple, blocking servo driver. Call refresh() repeatedly to hold position.
// It sends one pulse per call; it does not use interrupts or background PWM.
class Servo {
public:
    Servo() : pin_(0), pulse_us_(1500), attached_(false) {}
    bool attach(unsigned pin) {
        if (tang_pin_index(pin) < 0) return false;
        pin_ = pin;
        digitalWrite(pin_, LOW);
        pinMode(pin_, OUTPUT);
        attached_ = true;
        return true;
    }
    void write(unsigned angle) {
        if (angle > 180) angle = 180;
        pulse_us_ = 1000 + (angle * 1000u + 90u) / 180u;
    }
    bool writeMicroseconds(unsigned us) {
        if (us < 1000 || us > 2000) return false;
        pulse_us_ = us;
        return true;
    }
    void refresh() {
        if (!attached_) return;
        digitalWrite(pin_, HIGH);
        delayMicroseconds(pulse_us_);
        digitalWrite(pin_, LOW);
        delayMicroseconds(20000u - pulse_us_);
    }
    void detach() {
        if (attached_) { digitalWrite(pin_, LOW); pinMode(pin_, INPUT); }
        attached_ = false;
    }
private:
    unsigned pin_;
    unsigned pulse_us_;
    bool attached_;
};
