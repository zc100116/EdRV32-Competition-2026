# Geometry RF/constants: 1024×32 on existing SDP36

`rtl/tech/edrv32_ram_gpu2_geom_rf32.v` instantiates the existing
`edrv32_ram_gpu2_sdp36` / `ip_ram_gpu2_sdp36`; no additional vendor IP is required.
Create the underlying IP exactly as [SDP36](ip_ram_gpu2_sdp36.md): 1024×36 SDP,
common GPU clock, enabled synchronous read, no output register, no reset or init,
whole-word write, mixed-port collision returns old data.

Each geometry lane has three read replicas, twelve DRM instances in total.
Useful data occupy bits31:0 and bits35:32 are zero. RF rows0..447 contain
14 contexts ×32 registers. Replicas1/2 additionally use rows512..639 for the
128 constants; replica0 receives only masked RF writes. CONSTANTS commands
execute after preceding DRAW completion, so constant writes never overlap RF
writeback. There is no extra arbitration, collision bypass, or version store.

The macro read edge replaces the previous asynchronous RF capture edge. LOAD_ATTR uses the synchronous stage RAM read edge and eight regional select
flags on that same edge; attr_hold retains that RAM result while the operand
stage cannot advance. Its identity-swizzled attribute selects after RF swizzle/sign
modifiers, keeping the RAM data path within two LUTs before the operand edge. All RAM
data and attribute data retain no reset. Behavioral and physical reads hold when
disabled and agree on old-data read/write collision semantics.
