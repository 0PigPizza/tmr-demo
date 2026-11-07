#include <cassert>
#include "Servo.h"
unsigned last_pin, last_level, mode, delays[2], delay_count;
int main() {
 Servo s; assert(!s.attach(72)); assert(s.attach(73)); assert(mode==OUTPUT);
 s.write(90); s.refresh(); assert(delays[0]==1500 && delays[1]==18500 && last_level==LOW);
 delay_count=0; s.write(500); s.refresh(); assert(delays[0]==2000 && delays[1]==18000);
 assert(!s.writeMicroseconds(999)); s.detach(); assert(mode==INPUT);
}
