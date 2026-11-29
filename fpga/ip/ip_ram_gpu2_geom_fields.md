# Geometry synchronous output cache

`edrv32_gpu2_geom_fields` composes two existing
[SDP72](ip_ram_gpu2_sdp72.md) wrappers. No new vendor IP name/geometry.
Each physical bank is512×72, common clk_gpu, whole-word writes, enabled one-edge
read, output holds with read disabled, same-edge cross-port reads return old data.

| Logical port | Direction/width |
|---|---|
|clk,wr_en,rd_enable|input1|
|wr_addr,rd_addr|input9|
|wr_data|input128|
|rd_data|output128|

Logical address is{vertex slot6,field3}. Each bank stores64 payload bits and8
padding zeros. The read is accepted into the native RAM; its registered output
is consumed on the next edge, or held if the recipient stalls. The controller
can accept the next address on the same edge that consumes the prior response.
An accepted post request carries a10-bit context/phase/kind descriptor; data
stays in the existing native read output rather than an additional payload FIFO.
V STORE has write priority over post metadata, matching the preceding cache.
The A experiment's648 structural address/data FF and64 distributed-RAM leaves
are removed from the production cache. Total current G allocation is27 DRM:
RF12+PROGRAM5+seed1+stage2+cache2+tail4+metadata1.
