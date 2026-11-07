// Pin 74 is a general-purpose output. No servo example until it is wired.
void setup() { pinMode(74, OUTPUT); }
void loop() { digitalWrite(74, HIGH); delay(500); digitalWrite(74, LOW); delay(500); }
