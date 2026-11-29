# gpu-v2 §§2–6: C11 functional emulator, no GPU clock.
CC = gcc
CFLAGS = -std=c11 -Wall -Wextra -Werror -O2
BUILD = build/gpu-emu2
SRC = tools/gpu/emu2

all: $(BUILD)/gpu2-emu $(BUILD)/gpu2_emu.o $(BUILD)/test.so

$(BUILD):
	mkdir -p $@

$(BUILD)/gpu2-emu: $(SRC)/gpu2_emu.c $(SRC)/gpu2_emu.h $(SRC)/tables.inc $(SRC)/cli.c | $(BUILD)
	$(CC) $(CFLAGS) $(SRC)/gpu2_emu.c $(SRC)/cli.c -o $@

$(BUILD)/gpu2_emu.o: $(SRC)/gpu2_emu.c $(SRC)/gpu2_emu.h $(SRC)/tables.inc | $(BUILD)
	$(CC) $(CFLAGS) -c $(SRC)/gpu2_emu.c -o $@

$(BUILD)/test.so: $(SRC)/gpu2_emu.c $(SRC)/gpu2_emu.h $(SRC)/tables.inc $(SRC)/test_bridge.c | $(BUILD)
	$(CC) $(CFLAGS) -fPIC -shared $(SRC)/test_bridge.c -o $@

.PHONY: all

# Optional observer; default build and public API are unchanged.
trace: $(BUILD)/gpu2-trace

$(BUILD)/gpu2-trace: $(SRC)/gpu2_emu.c $(SRC)/trace.h $(SRC)/trace_cli.c | $(BUILD)
	$(CC) $(CFLAGS) -DGPU2_TRACE $(SRC)/gpu2_emu.c $(SRC)/trace_cli.c -o $@

.PHONY: trace
