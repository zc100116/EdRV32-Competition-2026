# Card 184 results
- HEAD：cba4456579e0fe6aa0b4105495cf10181ac3c6fd；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；开工G盘48.92GB。
- 复现：工程目录 powershell -NoProfile -File launch.ps1；pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p184/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom。
- 8种IP生成0错误0警告；端口、位宽、深度、读延迟与说明一致；SDP72/36与RF512同步读1拍，LUTRAM组合读，两个ROM OUT_REG=false、外部寄存1拍。
- 两ROM独立综合LUT INIT与MUX逐位求值，seed前4字3f7e03f8/3f7a232d/3f76603e/3f72b9d6；step前4字bed47fcc/bec544c0/beb6587b/bea7b7de，与hex完全一致；核对脚本和结果见artifacts。
## 时序
- 布通：是；最终未布通0；无位流。
- Slow WNS/TNS/WHS/THS：0.215/0.000/0.108/0.000 ns。
- Fast WNS/TNS/WHS/THS：2.566/0.000/0.100/0.000 ns。
- 估算频率 171.0571 MHz；布局后WNS +1.009ns；目标WNS≥+0.3ns按本轮结果判断。
- 最差5条setup（起点→终点，ns，级数）：
  - u_geom/command_r[1]/opit_0/CLK → u_geom/u_draw/state_r[539]/opit_0/CE；0.215；2。
  - u_geom/command_r[1]/opit_0/CLK → u_geom/u_draw/state_r[542]/opit_0/CE；0.215；2。
  - u_geom/command_r[1]/opit_0/CLK → u_geom/u_draw/state_r[538]/opit_0/CE；0.241；2。
  - u_geom/u_draw/u_sfu/so_exp_r[10]/opit_0_AQ_perm/CLK → u_geom/u_draw/u_sfu/res_data_r[18]/opit_0_L6Q_perm/I0；0.335；8。
  - u_geom/u_draw/u_lookup/half_r[3]/opit_0_L6Q_perm/CLK → u_geom/u_draw/u_lookup/idx_r[6]/opit_0_L6Q_perm/I4；0.391；1。
- 前200起点模块：u_draw/(self)=6；u_draw/u_engine=21；u_draw/u_fetch=63；u_draw/u_lookup=9；u_draw/u_sfu=23；u_geom/(self)=41；u_geom/u_bin=11；u_post/(self)=22；u_post/u_lane=4
- 前2000裕量<+0.3ns：3条；分桶见slack_hist.txt。
- Card183 three res_tag_r[2] -> clip rcp_r/rcp_ok_r paths: all absent from top 2000 paths.
## 资源
- 原生Map总计与G本体、主要层次如下（原生字段顺序LUT/FF/分布式RAM/APM/DRM；其后是其他器件）：
- edrv32_fpga_probe_gpu2_geom_top / 16151 / 20081 / 862 / 17 / 19
- + u_geom / 15688 / 18845 / 862 / 17 / 19
- + u_bin / 760 / 807 / 0 / 0 / 5
- + u_draw / 14639 / 17601 / 862 / 17 / 14
- + u_engine / 4999 / 6642 / 80 / 9 / 10
- + u_fetch / 993 / 1196 / 142 / 0 / 0
- + u_lookup / 1576 / 2135 / 143 / 0 / 0
- + u_post / 4289 / 4428 / 304 / 5 / 4
- + u_record / 155 / 339 / 128 / 0 / 0
- + u_sfu / 2274 / 2054 / 65 / 3 / 0
- ROM原生层次资源：
- |           + u_ipm_distributed_rom_ip_rom_gpu2_sfu_seed             | 46        | 23        | 0                   | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0
- |           + u_ipm_distributed_rom_ip_rom_gpu2_sfu_step             | 128       | 28        | 0                   | 0       | 0       | 0       | 0          | 0       | 0              | 0                    | 0           | 0        | 0        | 0          | 0      | 0         | 0          | 0         | 0        | 0        | 0        | 0             | 0           | 0
- CLMA/CLMS与控制集见clm.txt；引擎各lane FMA/short、SFU FMA、post子实例完整数字见resource_hier.txt。
## 扇出与用时
- 扇出前50及>16统计限制见fanout.txt；阶段秒数见stages.tsv。
## 问题与偏离
- 首个阶段前Flow-0048/0163为已知预解析问题，照录run.log；之后无E:。原生常量优化与未约束I/O警告照录。
## 本地路径
- G:/orca/p184/EdRV32-FPGA/gpu2_geom/；驱动run_geom.tcl、launch.ps1、run_geom.log、ipcore；完整原生报告reports/。
- Card183 comparison: 15903 LUT / 18835 FF / 17 APM / 19 DRM; WNS +0.269ns. This run misses +0.3ns target by 0.085ns.
- All 8 IDFs copied from p183; both ROM INIT_FILE absolute under p184; no RTL, constraints or repository scripts changed.
- IP instances: SDP72=7; SDP36=6; RF512=12; LUTRAM16=34; LUTRAM32=3; LUTRAM64=8; seed=1; step=1.
