BUILD_DIR ?= /opt/tang-arduino/build
SKETCH ?= examples/blink.cpp
LINKER ?= linker-rom.ld
include $(BUILD_DIR)/software/include/generated/variables.mak
include $(SOC_DIRECTORY)/software/common.mak

all: sketch.bin
sketch.o: $(SKETCH) TangCore.h FORCE
	$(TRIPLE)-g++ $(CXXFLAGS) -I$(CURDIR) -I$(CURDIR)/libraries/Servo -fno-exceptions -fno-rtti -include $(CURDIR)/TangCore.h -c $(SKETCH) -o $@
main.o: main.cpp
	$(TRIPLE)-g++ $(CXXFLAGS) -fno-exceptions -fno-rtti -c $< -o $@
crt0.o:
	$(CC) $(CFLAGS) -c $(CPU_DIRECTORY)/crt0.S -o $@
sketch.elf: sketch.o main.o crt0.o
	$(CC) $(LDFLAGS) -T $(CURDIR)/$(LINKER) -N -o $@ $^ $(PACKAGES:%=-L$(BUILD_DIR)/software/%) -Wl,--start-group $(LIBS:lib%=-l%) -Wl,--end-group -Wl,--gc-sections
sketch.bin: sketch.elf
	$(OBJCOPY) -O binary $< $@
clean:
	rm -f sketch.o main.o crt0.o sketch.elf sketch.bin
.PHONY: all clean FORCE
FORCE:
