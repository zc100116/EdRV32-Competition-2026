# Geometry bin metadata composite

One existing [SDP72](ip_ram_gpu2_sdp72.md) is instantiated as `u_metadata` in
`edrv32_gpu2_geom_bin`; no new vendor IP name or geometry. Only rows0..239
are used, indexed by tile. Native ports are clk/en1, read/write address9,
write/read data72; enabled one-edge read, old-data collision, no output register.

| Bits | Stored field |
|---|---|
|25:0|current block address31:6|
|50:26|pixel packet address31:7|
|54:51|pixel valid and item count3|
|71:55|zero padding|

Spec2.2/2.3 guarantees64-byte list blocks and128-byte pixel packets; omitted
bits are restored as zero. No runtime alignment check is added. FRAME_BEGIN
initializes addresses/count/valid through the write port, without a RAM reset.

Append acceptance prefetches append_tile; seal acceptance prefetches tile0;
ADVANCE prefetches the next tile. LOOKUP captures the existing read response.
Pixel comparison uses two registered equality halves with retained3-bit terms,
then CHECK combines them. This replaces the asynchronous metadata access without
adding lookup states or changing list bytes. The bin-only before/after benchmark
compares model bytes and all measured latency classes under fixed DDR handshakes.
