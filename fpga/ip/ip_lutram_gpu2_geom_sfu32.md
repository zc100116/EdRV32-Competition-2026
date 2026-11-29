# Geometry/SFU scratch: 32×32 using two existing LUTRAM leaves

`rtl/tech/edrv32_ram_gpu2_geom_sfu32.v` composes two existing
`edrv32_ram_gpu2_sfu_word16` / `ip_lutram_gpu2_sfu_word16` instances.
Create each primitive according to [word16](ip_lutram_gpu2_sfu_word16.md):
32×16 distributed SDP, common GPU clock, synchronous whole-word write,
asynchronous read, no reset or initialization. No new vendor primitive is needed.

One 32-bit unconditional register captures both asynchronous read halves, giving
the same one-edge read latency as the former DRM scratch. Nonblocking behavioral
writes preserve the old-data capture on a same-address read/write edge. The
existing 32-bit write-data capture and two regional forward flags select the new
word on that edge, matching the former scratch forwarding exactly. Each select
leaf drives sixteen data bits. No read enable or reset is added.

The shared SFU uses fourteen logical scratch banks, hence twenty-eight LUTRAM
leaves (224 LUTRAM LUTs) and 448 additional read FF, replacing fourteen DRM.
Arithmetic engines, modulo-four admission, and RCP/RSQ/LOG2/EXP2 response
latencies56/79/102/91 do not change. The seed ROM remains one DRM.
