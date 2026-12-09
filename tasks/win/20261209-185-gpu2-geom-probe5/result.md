# Card 185 results
- HEAD 703e4b76cd277cfb5d433dbd9ef94b2f9ca4f4b1; PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; G free at start 76.18 GB.
- Reproduce: powershell -NoProfile -File launch.ps1 in project directory; clk 6.061 ns.
- Eight IDFs copied from p184, regenerated; ROM INIT_FILE absolute p185 paths. Ports, widths and latency match specifications; ROM OUT_REG=false.
- Independent IP synthesis INIT/LUT/MUX evaluation: seed first4 3f7e03f8/3f7a232d/3f76603e/3f72b9d6; step bed47fcc/bec544c0/beb6587b/bea7b7de; both match hex and nonzero.
## Timing
- Routed successfully; no bitstream.
- Slow WNS/TNS/WHS/THS: 0.383/0.000/0.125/0.000 ns
- Fast WNS/TNS/WHS/THS: 2.609/0.000/0.100/0.000 ns
- Estimated frequency 176.1184 MHz; placement WNS +0.994 ns; target WNS >= +0.3 ns.
- Worst five setup (start, end, slack ns, levels):
u_geom/u_draw/u_engine/g_lane[2].u_fma/u_product/u_tail/u_apm/gopapm/CLK	u_geom/u_draw/u_engine/g_lane[2].u_fma/t1_value_r[7]/opit_0_L6QL5Q_perm/I1	0.383	16	max (slow corner)
u_geom/u_draw/u_engine/g_lane[2].u_fma/u_product/u_tail/u_apm/gopapm/CLK	u_geom/u_draw/u_engine/g_lane[2].u_fma/t1_value_r[5]/opit_0_L6QL5Q_perm/I4	0.395	16	max (slow corner)
u_geom/u_draw/u_fetch/q_left_r[3]/opit_0_L6Q_perm/CLK	u_geom/u_draw/u_fetch/q_acc_r[31]/opit_0_AQ_perm/CIN	0.417	6	max (slow corner)
u_geom/u_draw/u_fetch/x_col_d_r[1]/opit_0/CLK	u_geom/u_draw/u_fetch/x_row_r[112]/opit_0_L6Q_perm/I2	0.490	1	max (slow corner)
u_geom/u_draw/u_fetch/slot_next_r[4]/opit_0_L6QL5Q_perm/CLK	u_geom/u_draw/u_lookup/dir_valid_r[47]/opit_0_L6Q_perm/CE	0.491	5	max (slow corner)
- Top2000 paths below +0.3 ns: 0
- Top200 start modules: u_draw/(self)	1; u_draw/u_engine	28; u_draw/u_fetch	107; u_draw/u_lookup	13; u_draw/u_sfu	9; u_geom/u_bin	2; u_post/(self)	32; u_post/u_clip	8
- Card184 command_r[1] -> state_r[538]: not in top 2000
- Card184 command_r[1] -> state_r[539]: not in top 2000
- Card184 command_r[1] -> state_r[542]: not in top 2000
- Target passed: Slow WNS +0.383 ns >= +0.3 ns.
## Resources
- Native MAP totals and hierarchy (LUT/FF/distributed RAM/APM/DRM):
| edrv32_fpga_probe_gpu2_geom_top                                    | 16156     | 20282     | 862                 | 17      | 19      | 0       | 0          | 1       | 0              | 0                    | 0           | 0        | 0        | 0          | 3      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 1        
| + u_geom                                                           | 15693     | 19046     | 862                 | 17      | 19      | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|   + u_bin                                                          | 760       | 807       | 0                   | 0       | 5       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|   + u_draw                                                         | 14644     | 17802     | 862                 | 17      | 14      | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_engine                                                     | 5000      | 6585      | 80                  | 9       | 10      | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_fetch                                                      | 993       | 1196      | 142                 | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_lookup                                                     | 1575      | 2135      | 143                 | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_post                                                       | 4293      | 4428      | 304                 | 5       | 4       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_record                                                     | 155       | 339       | 128                 | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|     + u_sfu                                                        | 2274      | 2054      | 65                  | 3       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|           + u_ipm_distributed_rom_ip_rom_gpu2_sfu_seed             | 46        | 23        | 0                   | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
|           + u_ipm_distributed_rom_ip_rom_gpu2_sfu_step             | 128       | 28        | 0                   | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0        
- Card184 comparison: 15688 LUT / 18845 FF / 17 APM / 19 DRM; Slow WNS +0.215 ns.
- Yosys estimates LUT/FF: front4920/2734, engine6678/6381, SFU3209/1902, post8539/4246, draw728/851, bin1121/818, command1281/443, total26476/17375.
- Full native per-instance lane and post details: resource_hier.txt; CLMA/CLMS and control sets: clm.txt; histogram: slack_hist.txt.
## Fanout and stages
- fanout.txt lists top50; native high-fanout table is limited, >16 total unavailable; stages.tsv records wall time.
## Issues
- Initial local UTF-8 BOM driver error corrected and relaunched before first stage; initial_bom_error.log kept locally. No RTL, constraints or repository script changes.
- Known preparse Flow-0048/0163 before first stage retained in run.log; later errors checked. Unconstrained I/O and constant optimization warnings retained.
## Local paths
- G:/orca/p185/EdRV32-FPGA/gpu2_geom: ipcore, run_geom.tcl, launch.ps1, run_geom.log, reports (full native reports).

- Actual IP instances: SDP72=7, SDP36=6, RF512=12, LUTRAM16=34, LUTRAM32=3, LUTRAM64=8, seed=1, step=1.
- G vs card184 delta: +5 LUT, +201 FF; total G 15693 LUT/19046 FF/17 APM/19 DRM/862 distributed RAM; probe total 16156 LUT/20282 FF.
- Command self: 289 LUT/437 FF; front lookup+fetch:2568 LUT/3331 FF; draw self = draw less direct children (full hierarchy preserved).
- | Use of CLMA                       | 5221      | 30075         | 18
- | Use of CLMS                       | 1610      | 9875          | 17
- Control sets:422.
