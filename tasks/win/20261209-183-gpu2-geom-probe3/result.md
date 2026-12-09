# 卡 183 结果
- HEAD：020de78367330bfb37534c73fa829b5cd0545005；PDS 2022.2-SP6.1 build 138931；PG2L200H-6 FBB676；开工G盘51.92GB。
- 复现：工程目录 powershell -NoProfile -File launch.ps1；pds_shell.exe -file run_geom.tcl -work_dir G:/orca/p183/EdRV32-FPGA/gpu2_geom -project_name gpu2_geom。
- 8种IP生成0错误0警告；端口、位宽、深度、读延迟与说明一致；SDP72/36与RF512同步读1拍，LUTRAM组合读，两个ROM OUT_REG=false、外部寄存1拍。
- 两ROM独立综合LUT INIT与MUX逐位求值，seed前4字3f7e03f8/3f7a232d/3f76603e/3f72b9d6；step前4字bed47fcc/bec544c0/beb6587b/bea7b7de，与hex完全一致；核对脚本和结果见artifacts。
- Map实际IP实例：SDP72=7、SDP36=6、RF512=12、LUTRAM16=34、LUTRAM32=3、LUTRAM64=8、seed=1、step=1。
## 时序
- 布通：是；最终未布通0；无位流。
- Slow WNS/TNS/WHS/THS：0.269/0.000/0.142/0.000 ns。
- Fast WNS/TNS/WHS/THS：2.533/0.000/0.100/0.000 ns。
- 估算频率 172.6519 MHz；布局后WNS +1.003ns；满足6.061ns约束，未达WNS≥+0.3ns目标（差0.031ns）。
- 最差5条setup（起点→终点，ns，级数）：
  - u_geom/u_draw/u_sfu/res_tag_r[2]/opit_0_L6QL5Q_perm/CLK → u_geom/u_draw/u_post/u_clip/rcp_r[4]/opit_0/CE；0.269；2。
  - u_geom/u_draw/u_sfu/res_tag_r[2]/opit_0_L6QL5Q_perm/CLK → u_geom/u_draw/u_post/u_clip/rcp_r[5]/opit_0/CE；0.269；2。
  - u_geom/u_draw/u_sfu/res_tag_r[2]/opit_0_L6QL5Q_perm/CLK → u_geom/u_draw/u_post/u_clip/rcp_ok_r/opit_0_L6Q_perm/I2；0.284；2。
  - u_geom/u_bin/g_pair[0].u_bank/u_ip/U_ipm2l_sdpram_ip_ram_gpu2_sdp72/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/CLKB → u_geom/u_bin/g_pair[0].u_bank/u_ip/U_ipm2l_sdpram_ip_ram_gpu2_sdp72/ADDR_LOOP[0].DATA_LOOP[1].U_GTP_DRM18K_E1/gopdrm_18k/DA[4]；0.325；1。
  - u_geom/u_draw/u_post/u_lane/u_product/u_tail/u_apm/gopapm/CLK → u_geom/u_draw/u_post/u_lane/t1_value_r[9]/opit_0_L6QL5Q_perm/I1；0.351；15。
- 前200起点模块：u_draw/(self)=6；u_draw/u_engine=20；u_draw/u_fetch=81；u_draw/u_lookup=20；u_draw/u_sfu=37；u_geom/u_bin=9；u_post/(self)=9；u_post/u_lane=18
- 前2000裕量<+0.3ns：3条；分桶见slack_hist.txt。
- 4条旧路径：本轮原生2000条候选按终点筛选如下；若旧起点寄存器已删除，则以对应终点最差候选表示，未采样不推断裕量。
- u_lookup/idx_r[31]：未取得（不在原生2000条候选中）
- u_lookup/idx_r[27]：未取得（不在原生2000条候选中）
- u_fetch/q_acc_r[30]：未取得（不在原生2000条候选中）
- u_fetch/q_acc_r[29]：未取得（不在原生2000条候选中）
## 资源
- 原生Map总计与G本体、主要层次如下（原生字段顺序LUT/FF/分布式RAM/APM/DRM；其后是其他器件）：
- edrv32_fpga_probe_gpu2_geom_top / 16367 / 20071 / 862 / 17 / 19
- + u_geom / 15903 / 18835 / 862 / 17 / 19
- + u_bin / 759 / 807 / 0 / 0 / 5
- + u_draw / 14855 / 17591 / 862 / 17 / 14
- + u_engine / 4995 / 6642 / 80 / 9 / 10
- + u_fetch / 993 / 1196 / 142 / 0 / 0
- + u_lookup / 1576 / 2135 / 143 / 0 / 0
- + u_post / 4512 / 4418 / 304 / 5 / 4
- + u_record / 155 / 339 / 128 / 0 / 0
- + u_sfu / 2271 / 2054 / 65 / 3 / 0
- ROM原生层次资源：
- seed ROM：46 LUT/23 FF/0 DRM；含外部可使能读寄存。
- step ROM：128 LUT/28 FF/0 DRM；含外部可使能读寄存。
- 卡182 G：15682 LUT/18759 FF/17 APM/20 DRM，WNS +0.175ns；本轮对比以上G本体数值；Yosys估算front4920/2734、engine6678/6381、SFU3209/1902、post8539/4246、draw本层728/851、bin1121/818、命令1281/443、合计26476/17375（LUT/FF）。
- CLMA 5098/30075（17%），CLMS 1720/9875（18%），控制集416；引擎各lane FMA/short、SFU FMA、post子实例完整数字见resource_hier.txt。
- 命令状态u_geom本层（父减直接子）：289 LUT/437 FF/0 APM/0 DRM；front lookup+fetch=2569 LUT/3331 FF。
## 扇出与用时
- 扇出前50及>16统计限制见fanout.txt；阶段秒数见stages.tsv。
## 问题与偏离
- 初轮两个ROM相对INIT_FILE未找到，IP独立综合输出常零、主综合Adm-4019 empty；初轮自然结束并作废。协调者批准参照卡155改INIT_FILE为各hex绝对路径，重新生成并独立核对INIT后重跑；没有修改RTL、约束或仓库脚本。
- 首个阶段前Flow-0048/0163为已知预解析问题，照录run.log；之后无E:。原生常量优化与未约束I/O警告照录。
## 本地路径
- G:/orca/p183/EdRV32-FPGA/gpu2_geom/；驱动run_geom.tcl、launch.ps1、run_geom.log、ipcore；完整原生报告reports/。
- 收尾命令（git worktree remove及工程中间产物删除）被自动审批整体拒绝，原文 rejected: blocked by policy；未换方式重试，worktree及工程中间产物保留。
