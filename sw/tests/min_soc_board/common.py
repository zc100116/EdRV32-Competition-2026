#!/usr/bin/env python3
# File: common.py; min-soc-spec 7.4; shared software compilation; clock: host.
"""Compile the board program and identical Spike reference inputs."""
import json
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TUNING = ['-funroll-all-loops', '-finline-limit=600', '-falign-functions=8',
          '-falign-jumps=8', '-falign-loops=8', '-mbranch-cost=1']
FORMATS = {'none': ('', 'ilp32', 0), 'f': ('f', 'ilp32f', 1), 'fd': ('fd', 'ilp32d', 2)}
WORKLOADS = {'matrix': 0, 'vertex': 1, 'physics': 2, 'whetstone': 3}


def run(command):
    subprocess.run([str(part) for part in command], cwd=ROOT, check=True)


def flags(fmt):
    extension, abi, number = FORMATS[fmt]
    return [f'-march=rv32im{extension}_zicsr_zifencei_zba_zbb', f'-mabi={abi}',
            '-std=c11', '-Wall', '-Wextra', '-Werror', '-O2', '-ffreestanding',
            '-fno-builtin', '-ffunction-sections', '-fdata-sections',
            '-DEDRV32_SOC_MAP_H', '-include', ROOT / 'sw/bsp/include/min_soc_map.h',
            '-I' + str(HERE), '-I' + str(ROOT / 'sw/bsp/include'),
            '-I' + str(ROOT / 'sw/drivers/include'), f'-DMIN_FMT={number}']


def compile_one(source, destination, options):
    destination.parent.mkdir(parents=True, exist_ok=True)
    run(['riscv-none-elf-gcc', *options, '-c', source, '-o', destination])
    return destination


def workload_names(fmt):
    return [f'{name}_{precision}' for precision in (['s', 'd'] if fmt == 'fd' else ['s'])
            for name in WORKLOADS] if fmt != 'none' else []


def workload_objects(out, fmt):
    objects = []
    kernels = ['sink', 'matrix', 'other', 'result', 'vertices', 'normals', 'velocity', 'output']
    whetstone = ['T', 'T1', 'T2', 'E1', 'J', 'K', 'L', 'whet_sink', 'PA', 'P0', 'P3']
    for name in workload_names(fmt):
        workload, precision = name.split('_')
        prefix = 'fp_' + name
        symbols = whetstone if workload == 'whetstone' else kernels
        defines = [f'-D{symbol}={prefix}_{symbol}' for symbol in symbols]
        options = [*flags(fmt), '-ffp-contract=fast', '-fno-math-errno',
                   '-Dstart_time=fp_begin', '-Dstop_time=fp_end',
                   f'-Dmain={prefix}_main', f'-DWORKLOAD={WORKLOADS[workload]}',
                   *(['-DSINGLE'] if precision == 's' else []), *defines]
        source = ROOT / 'tools/cpu/eval/workloads/fp' / (
            'whetstone.c' if workload == 'whetstone' else 'kernels.c')
        objects.append(compile_one(source, out / (prefix + '.o'), options))
    return objects


def linker(out, fmt, reference=False):
    regions = json.loads((ROOT / 'rtl/include/min_soc_address_map.json').read_text())
    memory = ''.join(f'  {r["name"]} (rwx) : ORIGIN = {r["base"]}, LENGTH = {r["size"]}\n'
                     for r in regions['regions'] if r['name'] in ('ROM', 'SRAM', 'DDR'))
    region = 'DDR' if reference else 'SRAM'
    fp_sections = ''
    for name in workload_names(fmt):
        prefix = 'fp_' + name
        fp_sections += (f'    .{prefix} ALIGN(8) : {{ __{prefix}_start = .;\n'
                        f'        *{prefix}.o(.data .data.* .sdata .sdata.* '
                        '.bss .bss.* .sbss .sbss.* COMMON)\n'
                        f'        . = ALIGN(4); __{prefix}_end = .; }} > {region} :fp\n')
    script = f'''/* Generated from min_soc_address_map.json; min-soc-spec 5.1/7.4. */
MEMORY {{
{memory}}}
OUTPUT_ARCH(riscv)
ENTRY(_start)
PHDRS {{ text PT_LOAD FLAGS(5); fp PT_LOAD FLAGS(6);
         data PT_LOAD FLAGS(6); bss PT_LOAD FLAGS(6); }}
SECTIONS {{
    .text : {{ KEEP(*(.text.start)) *(.text .text.*) }} > {region} :text
    .rodata : {{ *(.rodata .rodata.* .srodata .srodata.*) }} > {region} :text
{fp_sections}
    __data_image = ALIGN(MAX(4, ALIGNOF(.data)));
    .data (__data_image + SIZEOF(.data)) : AT(__data_image) {{
        __data_start = .;
        __global_pointer$ = . + 0x800;
        *(.data .data.* .sdata .sdata.*)
        . = ALIGN(MAX(4, ALIGNOF(.data))); __data_end = .;
    }} > {region} :data
    __data_load = LOADADDR(.data);
    .signature ALIGN(16) : AT(ADDR(.signature)) {{
        begin_signature = .; KEEP(*(.signature)) end_signature = .;
    }} > {region} :data
    .tohost ALIGN(64) (NOLOAD) : AT(ADDR(.tohost)) {{
        __bss_start = .; KEEP(*(.tohost))
    }} > {region} :bss
    .bss ALIGN(8) (NOLOAD) : AT(ADDR(.bss)) {{
        *(.bss .bss.* .sbss .sbss.* COMMON)
        . = ALIGN(8); __bss_end = .;
    }} > {region} :bss
    __stack_top = ORIGIN({region}) + LENGTH({region});
    __stack_bottom = __stack_top - 8192;
    ASSERT(__bss_end <= __stack_bottom, "image plus 8192-byte stack exceeds memory")
    /DISCARD/ : {{ *(.comment .eh_frame .riscv.attributes) }}
}}
'''
    path = out / 'image.ld'
    path.write_text(script)
    return path


def link(out, fmt, objects, reference=False):
    elf = out / ('reference.elf' if reference else 'min_soc_board.elf')
    run(['riscv-none-elf-gcc', *flags(fmt)[:2], '-nostdlib', '-Wl,--gc-sections',
         '-Wl,-Map,' + str(out / 'image.map'), '-T', linker(out, fmt, reference),
         *objects, '-lm', '-lc', '-lgcc', '-o', elf])
    return elf
