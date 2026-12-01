#!/bin/bash
# CPU v3 sizing study: run.sh <model> <im|imc> <DDR cycles>. See README.md.
set -e
. ~/.local/opt/edrv32/env.sh
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../../../.." && pwd)
MODEL=$1; V=$2; DDR=$3; ISA=rv32${V}_zicsr_zifencei_zba_zbb
TRACES=${TRACES:-$ROOT/build/v017/input}
B=$ROOT/build/cpu3_eval; mkdir -p "$B/$V"
g++ -O2 -o "$B/$MODEL" "$HERE/$MODEL.cpp"
sy() { riscv-none-elf-nm "$1" | awk -v s="$2" '$3==s{print $1}'; }
CM=$B/$V/coremark
if [ ! -f "$CM/coremark.elf" ]; then
  make -s -j1 -C "$ROOT/sw" PROGRAM=coremark MEMORY=sram OUT="$CM" ARCH=$ISA \
    "CFLAGS=-march=$ISA -mabi=ilp32 -std=c11 -Wall -Wextra -O3 -funroll-all-loops -finline-limit=600 -falign-functions=8 -falign-jumps=8 -falign-loops=8 -mbranch-cost=1 -ffreestanding -fno-builtin -ffunction-sections -fdata-sections -I$ROOT/sw/bsp/include -I$ROOT/sw/apps/coremark -I$ROOT/third_party/coremark -DITERATIONS=10" \
    "BSP=sw/bsp/start.S verif/block/cpu2_core/env/coremark_host.c" \
    "LDFLAGS=-nostdlib -Wl,--gc-sections -Wl,-T,sw/bsp/ld/sram.ld -Wl,--defsym,cpu2_console=0x40007000"
fi
OUT=$B/${MODEL}_${V}_$DDR.txt; : > "$OUT"
ulimit -v 2000000
EN=$(riscv-none-elf-readelf -h "$CM/coremark.elf" | awk '/Entry/{print $4}')
spike --isa=${ISA}_zicntr --priv=m --pmpregions=0 --disable-dtb \
  -m0x10000000:0x40000,0x40000000:0x10000,0x80000000:0x1000000 --pc=$EN -l --log-commits \
  --log=/dev/stdout "$CM/coremark.elf" 2>/dev/null |
  "$B/$MODEL" $(sy "$CM/coremark.elf" start_time) $(sy "$CM/coremark.elf" stop_time) coremark $DDR >> "$OUT"
I=0
for N in hash tree qsort lz interp copy; do
  E=$B/$V/$N.elf
  riscv-none-elf-gcc -march=$ISA -mabi=ilp32 -mcmodel=medany -O2 -DK=$I -nostdlib -nostartfiles \
    -T "$HERE/k.ld" "$HERE/s.S" "$HERE/k.c" -lgcc -o "$E"
  spike --isa=$ISA --priv=m -m0x80000000:0x1000000 -l --log-commits --log=/dev/stdout "$E" 2>/dev/null |
    "$B/$MODEL" $(sy "$E" start_time) $(sy "$E" stop_time) $N $DDR >> "$OUT"
  I=$((I + 1))
done
for N in vision render; do
  E=$TRACES/$N/coremark.elf
  "$B/$MODEL" $(sy "$E" start_time) $(sy "$E" stop_time) $N $DDR < "$TRACES/$N/spike.log" >> "$OUT"
done
echo "$OUT"
