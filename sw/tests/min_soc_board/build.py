#!/usr/bin/env python3
# File: build.py; min-soc-spec 7.4; six board/simulation image builds; clock: host.
"""Build the six board images, six simulation images and unchanged BIOS v0.18."""
import json
import struct
import subprocess
import sys
sys.dont_write_bytecode = True
from common import HERE, ROOT, FORMATS, TUNING, flags, compile_one, link, run
from common import workload_objects

sys.path.insert(0, str(ROOT / 'tools/fpga'))
from mem_init import pack_image


def memory_images(elf, out):
    blob = elf.read_bytes()
    header = struct.unpack_from('<16sHHIIIIIHHHHHH', blob)
    regions = json.loads((ROOT / 'rtl/include/min_soc_address_map.json').read_text())['regions']
    images = {name: [] for name in ('rom', 'sram', 'ddr')}
    for index in range(header[10]):
        kind, offset, _vaddr, address, size, _memsize, _flags, _align = struct.unpack_from(
            '<IIIIIIII', blob, header[5] + index * header[9])
        if kind != 1 or size == 0:
            continue
        region = next(r for r in regions if int(r['base'], 0) <= address and
                      address + size <= int(r['base'], 0) + int(r['size'], 0))
        images[region['name'].lower()].append(
            (address - int(region['base'], 0), blob[offset:offset + size]))
    for name, segments in images.items():
        (out / (name + '.hex')).write_text(''.join(
            f'@{address:08x}\n' + data.hex('\n') + '\n'
            for address, data in sorted(segments)))


def build(width, fmt, simulation):
    config = f'w{width}_{fmt}'
    directory = 'min_soc_board_sim' if simulation else 'min_soc_board'
    out = ROOT / 'build/sw' / directory / config
    out.mkdir(parents=True, exist_ok=True)
    iterations = 1 if simulation else 10000
    options = [*flags(fmt), f'-DMIN_WIDTH={width}', f'-DCOREMARK_ITERATIONS={iterations}',
               *(['-DMIN_SIM'] if simulation else [])]
    sources = [ROOT / 'sw/bsp/start.S', HERE / 'console.c', HERE / 'main.c',
               HERE / 'traps.S', HERE / 'ops.c', HERE / 'perf.c', ROOT / 'sw/bsp/cache.c']
    sources += [ROOT / 'sw/drivers' / (name + '.c') for name in ('uart', 'gpio', 'clint', 'plic')]
    objects = [compile_one(source, out / (source.stem + '.o'), options) for source in sources]
    core = ROOT / 'third_party/coremark'
    compiler = subprocess.check_output(['riscv-none-elf-gcc', '-dumpfullversion'],
                                       text=True).strip()
    core_options = [*options, *TUNING, '-I' + str(ROOT / 'sw/apps/coremark'),
                    '-I' + str(core), f'-DITERATIONS={iterations}',
                    '-Dee_printf=coremark_printf', '-Dmain=coremark_main',
                    '-DBUILD_COMPILER="GCC ' + compiler + '"',
                    '-DBUILD_CFLAGS="' + ' '.join(str(x) for x in
                                                ['-O2', *TUNING]) + '"']
    core_sources = [core / (name + '.c') for name in
                    ('core_main', 'core_list_join', 'core_matrix', 'core_state', 'core_util')]
    if simulation:
        # The testplan explicitly removes only this duration check in simulation.
        adapted = out / 'core_main.c'
        adapted.write_text(core_sources[0].read_text().replace(
            'if (time_in_secs(total_time) < 10)', 'if (0)'))
        core_sources[0] = adapted
    core_sources.append(HERE / 'core_port.c')
    # Coordinator-authorized diagnostic exception for the unchanged upstream file.
    objects += [compile_one(source, out / (source.stem + '.o'), core_options +
                            (['-Wno-maybe-uninitialized']
                             if source.name == 'core_list_join.c' else []))
                for source in core_sources]
    objects += workload_objects(out, fmt)
    elf = link(out, fmt, objects)
    memory_images(elf, out)
    with (out / 'min_soc_board.dis').open('w') as stream:
        subprocess.run(['riscv-none-elf-objdump', '-d', str(elf)], stdout=stream, check=True)
    symbols = {}
    for line in subprocess.check_output(['riscv-none-elf-nm', str(elf)], text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            symbols[fields[2]] = int(fields[0], 16)
    base = int(next(r['base'] for r in json.loads(
        (ROOT / 'rtl/include/min_soc_address_map.json').read_text())['regions']
                    if r['name'] == 'SRAM'), 0)
    used = symbols['__bss_end'] - base + 4096
    remaining = symbols['__stack_bottom'] - symbols['__bss_end']
    size = subprocess.check_output(['riscv-none-elf-size', str(elf)], text=True)
    print(size, end='')
    print(f'{directory}/{config}: SRAM used={used} remaining={remaining}', flush=True)
    if not simulation:
        pack_image(out / 'sram.hex', 16384,
                   ROOT / 'build/fpga/min_soc' / config / 'ip_ram_sram128.dat')
    return f'| {config} | {used} | {remaining} |'


def main():
    run(['make', '-j', '1', '-C', ROOT / 'sw', 'SOC=min', 'PROGRAM=bootloader',
         'OUT=' + str(ROOT / 'build/sw/min_soc_boot')])
    pack_image(ROOT / 'build/sw/min_soc_boot/rom.hex', 2048,
               ROOT / 'build/fpga/min_soc/ip_rom_boot.dat')
    rows = []
    for simulation in (False, True):
        for width in (1, 2):
            for fmt in FORMATS:
                row = build(width, fmt, simulation)
                if not simulation:
                    rows.append(row)
    (ROOT / 'build/sw/min_soc_board/sizes.md').write_text('\n'.join(rows) + '\n')


if __name__ == '__main__':
    main()
