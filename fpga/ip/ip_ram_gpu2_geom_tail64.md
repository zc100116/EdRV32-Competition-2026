# Geometry tail64 composite

G2-05 B uses four existing `ip_ram_gpu2_sdp72` instances through
`edrv32_ram_gpu2_sdp72`. No new vendor IP geometry/name is introduced.
Generate each instance as [SDP72](ip_ram_gpu2_sdp72.md):512×72, enabled
one-edge read, no output register, same-edge cross-port collision reads old data.

| Per-bank port | Direction/width |
|---|---|
| clk,wr_en,rd_en | input1 |
| wr_addr,rd_addr | input9 |
| wr_data | input72 |
| rd_data | output72 |

Each tile owns two rows;240 tiles use480 rows. Bits31:0 hold the even32-bit
word,67:36 the odd word; padding35:32 and71:68 is zero. The original96-bit
item writes three consecutive words. One pair is complete, one needs its neighbor
preserved. CHECK prefetches that row; INSERT merges the old neighbor and writes.
ADVANCE prefetches row0 before insertion into a newly allocated successor.
No additional bin state or append edge is introduced. FRAME_END reads both rows,
restores the two256-bit beats, zeros unused words and supplies word15's next/count.
Allocation before a full-block write and final B-response ordering stay unchanged.
