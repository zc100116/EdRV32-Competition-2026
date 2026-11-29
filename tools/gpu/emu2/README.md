# GPU v2 C functional emulator

This is the C11 port of `tools/gpu/model/v2/`, for `gpu-v2-spec.md` v0.33 plus confirmed G-M07 coverage rules.
The v0.3 emulator in `tools/gpu/emu/` remains independent and unchanged.
Only the C11 standard library and compiler `__int128` are used; no host floating
point arithmetic, external libraries, threads, cycle scheduler or texture cache.
SFU seed bit patterns and the integer Q8 logarithm table are in `tables.inc`.
FP32 FMA uses sixteen 64-bit limbs to preserve the complete exact dyadic sum
before RNE; setup/perspective use the Python model's integer rounding positions.

`gpu2_emu.h` exposes create/destroy, APB offset read/write, IRQ and `run`.
The caller owns a contiguous DDR allocation beginning at physical address zero.
Create returns NULL if allocation fails. DOORBELL locks the descriptor address
and count, accepting at most two lists; `gpu2_emu_run` completes them in submission
order. This matches Python `Gpu`, including sticky error/IRQ and ABORT behavior.
FRAME_END renders synchronously. Unimplemented registers, including PERF, read
zero, as in Python. CAPS is `0x23`. PROGRAM scheduling bytes are ignored.
Undefined command opcodes, including disabled DRAW_QUAD, produce ERR_CODE=1.
Width-one points and diamond-exit lines use Q4 integer coverage and half-open
endpoints. Smooth points use squared Q4 distance; smooth lines use FP32 squared
distance with one setup RCP. Both use the generated 64-entry UNORM8 tables in
`model/v2/coverage_tables.py`, mirrored in `tables.inc`. Point sprite replacement
is independent for each texture unit; line Z/color/fog are screen linear and
texture coordinates use the existing perspective and helper LOD arithmetic.
DDR accesses outside the caller's allocation print zero-based command index,
physical address and length, then `abort()`. They are host errors, not AXI faults.

Build from the repository root, one compiler process at a time:

```sh
flock /tmp/edrv32-sim.lock timeout 60 bash -c \
  'ulimit -v 307200; make -j1 -f tools/gpu/emu2/Makefile'
```

The CLI accepts `DDR.segments ACTIONS.bin RESULT.bin`. All integers below are
unsigned little-endian uint32, all addresses are physical offsets, and files
contain no padding. The output directory must exist.

- DDR: allocation byte count, segment count, then `(address, byte_count, bytes)`
  for each segment. Unwritten allocation bytes start as zero, matching `Ddr`.
- Actions: action count, then `(operation, address, value)` triples. Operation 0
  writes APB, 1 calls `run` (other fields zero), 2 exports the target descriptor
  at `address`, and 3 exports `value` consecutive DDR bytes at `address`.
- Result: action count; for each action, operation, its optional export, then
  all 69 APB words at offsets `0x000..0x110` followed by IRQ (0/1). A target
  export begins with row-region count `3*height`, followed by C/D/S for each row
  as `(address, byte_count, bytes)`. Color/depth pitches are honored. Packed
  depth rows contain D24S8 words, and S is also exported as one byte per pixel.
  A raw DDR export is one `(address, byte_count, bytes)` with no region count.

`encode.py` converts a Python sparse `Ddr` and action sequence to these files:

```python
from tools.gpu.emu2.encode import image, actions
image('build/gpu-emu2/frame.segments', ddr, 8*1024*1024)
actions('build/gpu-emu2/frame.actions', [
    (0, 0x20, command_address), (0, 0x24, command_count), (0, 0x28, 0),
    (1, 0, 0), (2, target_descriptor_address, 0)])
```

```sh
build/gpu-emu2/gpu2-emu build/gpu-emu2/frame.segments \
  build/gpu-emu2/frame.actions build/gpu-emu2/frame.result
python3 -B tools/gpu/emu2/compare.py build/gpu-emu2/frame.segments \
  build/gpu-emu2/frame.actions
```

`compare.py` gives exactly the same files to Python `Gpu` and the CLI and compares
every output byte, including registers and IRQ after every action. Insert export
actions between `run` actions for segmented readback. Operation 3 can compare
vertex records, bin blocks and unwritten padding in addition to C/D/S.

The regression runs on `sim-vm` in an independent directory with the read-only
`tools/gpu/model/`, `tools/gpu/scene/`, `tools/gpu/study/`, `tools/gpu2/` and
`rtl/include/regs/gpu.json` dependencies. The legacy package initializer imports
the scene schema even when running only v2 tests:

```sh
make -j1 -f tools/gpu/emu2/Makefile
python3 -B -u tools/gpu/emu2/selftest.py
```

It retains all original selftest assertions. `test_bridge.c` is a private test
translation unit for direct FP32/SFU/source48, geometry-tail and tile comparison;
it is excluded from the public library and CLI. Geometry test instruction objects
are encoded using physical registers/constants. Complete command fixtures also
cover all texture formats/MIN/MAG pairs, both units, COMBINE functions, all vertex
opcodes, segmented readback, queued lists, ABORT and opcode failures.
`compare.point_line_scenes()` adds 76 command scenes for points, lines, strips,
loops, smooth coverage, texture, scissor, clipping and tile boundaries. The
point/line selftest also checks rational diamond intersections and hand-derived
coverage/interpolation/texture values. Differential expectations come from Python v2.
