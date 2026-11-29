# Geometry F/V/B stage store: two existing 512×72 SDP macros

The geometry draw package instantiates two `edrv32_ram_gpu2_sdp72` wrappers in
parallel. Each stores64 useful bits and8 zero padding bits; together they expose
512×128 useful bits, with one synchronous whole-row write and one enabled
synchronous read. Create the underlying vendor IP as
[ip_ram_gpu2_sdp72](ip_ram_gpu2_sdp72.md): no output register, reset, byte enable,
or initialization; same-address read/write observes the old word. Both macros
share the GPU clock, row addresses, and enables. No additional vendor IP is needed.

| Rows | Purpose |
|---|---|
| 0–127 / 128–255 | Two attribute banks; `{context[3:0], attribute[2:0]}`,14×6 useful fields each |
| 256–303 | Three16-row miss-descriptor banks; source index32 and FIFO cache slot6 |
| 304–399 | Three32-row primitive queues; slots6×3, size2, provoking2, snapshot mask3 |
| 400–511 | Fourteen8-row projection/record contexts |

Only the fourteen legal contexts are used. Projection fields0–3 hold divided
position, screen FP32, and two texture vectors. Once these fields have been read
by the ordered packer, the same rows hold4(normal) or6(extended) record halves;
extended records still advance the DDR allocator by128 bytes.

Vertex attribute reads own the read port; an attribute result held in the vertex
operand stage retains the RAM output until consumed. Other clients use a
request/grant arbiter with a one-edge response. A non-granted request may be
arbitrated again; its owner/address are captured only at grant. Background vector
results own the write point, followed by record packing and then frontend writes;
the frontend holds accepted DDR data through RREADY backpressure.

The two attribute banks are allocated before fill and released at vertex END.
The three descriptor/primitive banks remain allocated through ordered record
completion and primitive consumption. Projection storage is owned by the oldest
backend batch. These lifetimes keep all simultaneous accesses to distinct rows;
no collision forwarding, extra version store, or data reset is added.
