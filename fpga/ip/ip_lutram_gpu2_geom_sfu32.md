# Geometry/SFU scratch: 32×32 using two existing LUTRAM leaves

`rtl/tech/edrv32_ram_gpu2_geom_sfu32.v` composes two existing
`edrv32_ram_gpu2_sfu_word16` / `ip_lutram_gpu2_sfu_word16` instances.
Create each primitive according to [word16](ip_lutram_gpu2_sfu_word16.md):
32×16 distributed SDP, common GPU clock, synchronous whole-word write,
asynchronous read, no reset or initialization. No new vendor primitive is needed.

Five address FF replace the former32-bit read FF,32-bit forwarding-data capture,
and two forward flags per bank. The registered address drives the two asynchronous
16-bit read leaves (sixteen LUTRAM sinks per address bit). A synchronous write on
the read-address edge is visible after that edge, matching the previous explicit
new-data forwarding; there is no added edge. No reset or read enable is added.

Fourteen logical banks retain twenty-eight LUTRAM leaves (224 proxy LUTRAM LUTs).
The retiming removes854 fabric FF structurally (14×(66−5)); final mapped savings
are measured with the complete SFU. Arithmetic admission and response latencies
remain II4 and56/79/102/91. The seed ROM remains one DRM.
