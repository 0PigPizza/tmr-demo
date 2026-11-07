#pragma once
#define LOW 0
#define HIGH 1
#define INPUT 0
#define OUTPUT 1
extern unsigned last_pin, last_level, mode, delays[2], delay_count;
inline int tang_pin_index(unsigned p) { return p>=73 && p<=76 ? int(p-73) : -1; }
inline void digitalWrite(unsigned p, unsigned x) { last_pin=p; last_level=x; }
inline void pinMode(unsigned, unsigned x) { mode=x; }
inline void delayMicroseconds(unsigned us) { delays[delay_count++]=us; }
