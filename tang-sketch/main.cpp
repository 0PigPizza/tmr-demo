// LiteX's bare-metal startup initializes memory but not C++ constructors.
extern "C" {
typedef void (*init_fn)();
extern init_fn __preinit_array_start[], __preinit_array_end[];
extern init_fn __init_array_start[], __init_array_end[];
}
void setup();
void loop();
extern "C" int main() {
    for (init_fn* p = __preinit_array_start; p != __preinit_array_end; ++p) (*p)();
    for (init_fn* p = __init_array_start; p != __init_array_end; ++p) (*p)();
    setup();
    for (;;) loop();
}
