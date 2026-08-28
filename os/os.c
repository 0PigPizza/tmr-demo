#include "os_config.h"

// The UART status register reads non-zero while a byte is in flight.
static void uart_print(const char *text) {
  while (*text != '\0') {
    while (*uart_out != 0) {
    }
    *uart_out = (unsigned char)*text;
    ++text;
  }
}

void run(void) {
  while (1) {
    uart_print("Hello world\r\n");
  }
}
