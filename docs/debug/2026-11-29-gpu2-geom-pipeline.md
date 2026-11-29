# Geometry A pipeline bring-up

Baseline functional/storage commits: `bd9619320`, `e39741d3a`.
Reproduce the current boundary scoreboard with
`ssh sim-vm`, an independent checkout, and
`python3 verif/block/gpu2_geom/run.py --progress`.
All numerical/DDR expectations come from the unchanged Python v2 model.

## Accepted bin AW lost its owner

The serial geometry top selected its write source directly from
`draw_write_active`. With concurrent record production, the bin could accept AW
and then lose W/B ownership when a record became active. Simulation stopped
making progress at command16: backend waited for bin completion, record streamer
waited for B, and writes stayed66. The root fix is transaction ownership chosen
before AW and retained until B, including gpu_stop drain. There is no replay or
alternate data path. The existing byte scoreboard then progressed beyond this
case with both producers active.

## Snapshot copied a younger, unfinished vertex

At the FIFO boundary `[0,63,64]`, source0 was the victim, while source63 had only
been reserved in the current frontend batch. Copying both partial operands to
the two snapshot slots captured source63's old metadata from the preceding
DRAW: `0x42a80`, whereas the expected new record was `0x43c80`. Tag-generation
checks alone passed because reservation had already installed the new tag.

The fix copies only partial operands equal to the imminent victim; younger
operands remain in the cache and retain their ordinary batch reference. If both
partial operands equal the victim, each is copied to its corresponding existing
snapshot slot. No new buffer, reference counter, or bypass is added. The testbench
now checks completed data generation at snapshot capture as well as unchanged
tag generation at consumption. All107 command/9 frame/8278 write-beat comparisons,
including FIFO wrap and both grids, passed after this correction.

## Backend throughput

The first correct A implementation measured45.582031 clocks/vertex on D1's middle
256 completions. Moving Q4 to the packer removed405 alignment FF; pipelining RAM
reads removed idle fetch states. A separate RCP queue prevents a request waiting
for SFU phase from blocking vector operations, and ready contexts are selected
without a full14-context polling delay. The next measured middle window was
39.453125 clocks/vertex; numerical, lifetime and write-byte comparisons still
passed. Overlapping reciprocal/outcode work then measured38.335938; issuing the
independent position/texture multiplies before the final screen FMA measured
37.878906. The last FMA return follows both texture returns, so packing begins
only after every field is available without an added return buffer. Both changes
passed the same107-command byte/lifetime scoreboard. The proposed <=35 target
is still unmet; only RTL measurements are used, without a cycle model.

The first final resource proxy measured34282 LUT/19223 FF/14 APM/28 DRM, versus
the storage baseline31454/18421/14/26. Its20-level aggregate path includes
background queue readiness, context selection, field selection and shared RAM
arbitration. This is not a PDS timing pass. Removing repeated post-selection
decodes and directly forming the selected context word from one-hot grants is
measured in250d7952a without an extra queue or arithmetic unit. Post depth fell
from10 to8; aggregate depth fell20 to19. The final whole package measured34371
LUT/19223 FF/14 APM/28 DRM, or+2917 LUT/+802 FF/+0 APM/+2 DRM versus e397.
The LUT increment exceeds the approved estimate upper bound plus30% (2600 LUT)
by317 LUT. This and the still-unmet D1 target require coordinator review; no
pass is inferred from the proxy. Detailed leaf results are in the geometry report.
