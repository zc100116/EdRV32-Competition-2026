# GPU v2 geometry RTL 测量报告（2026-11-29）
依据：gpu-v2-spec v0.36几何条款（w12[17] smooth点副本，smooth点/全部线bbox扩16Q4）；包间接口4.1/4.4/4.5保持不变。
提交：最终RTL9c8f70926（native81c4e2e93、Z a0f9783c8；R3基线9695652a3），工具fc25e2d9f；逐批测量见附录；原功能5272fb4ae（探针lint）、5e058e76d（命令/几何/边界比较）、bd9619320（14个不同miss/FIFO寿命）、794535c3d（分阶段实测）、e39741d3a（RF/SFU存储替换）；250d7952a（F/V/B流水、共享算术与stage RAM、生产post单测）。
工具：Verilator 5.051 devel、Yosys 0.67+94；GPU150MHz，资源为XC7黑盒代理参考，FF含SRL等效位；最终面积版代理见表，PDS卡118三轮实测为面积优化前基线；以165MHz实际slack为准，级数/扇出仅参考，不作为门限。
结构：F（装配、索引FIFO、属性聚拢）→V（4lane/14context静态微码）→B（outcode/投影、裁剪、面积/bbox/bin）；三批引用独立存活，计算只使用既有4lane/2SFU，另有2个18×18面积APM。
全部下表方向以列出的接收模块为准；clk_i/rst_n_i为1位输入，valid/ready未注明位宽均1；记录/属性vec4为128位。DDR口引用冻结接口4.5，不重复列入包内表。
<table><caption>top→draw 命令</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>cfg_valid/beat3/data256/pixel32；program_write/addr10/data176；constant_write/addr7/data128；frame_valid/width12/height12/columns5/vertex32/clip32；draw_valid/kind3/indexed/index_base32/first32/count32；gpu_stop</td></tr><tr><td>出</td><td>cfg_done；draw_ready；done/idle/quiet；perf20；write_active</td></tr></table>
<table><caption>draw→front 批生命周期</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>start/kind3/indexed/first32/count32/index_base32；attribute_base192/stride48/components18/used_attributes6；allocate_valid/batch2/bank；seal_ready；release3/saved_consumed/gpu_stop</td></tr><tr><td>出</td><td>allocate_ready；seal_valid/batch2/vertices5/primitives6/first_slot6/bank；early_seal/miss/finished/quiet</td></tr></table>
<table><caption>front→assemble 图元</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>draw_valid/kind3/count32；prim_ready</td></tr><tr><td>出</td><td>draw_ready；prim_valid/size2/provoking2/pos0,pos1,pos2各32；idle</td></tr></table>
<table><caption>front→index FIFO标签</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>clear；lookup_valid/index32；result_ready；insert/index32</td></tr><tr><td>出</td><td>lookup_ready；result_valid/hit/slot6；insert_slot6</td></tr></table>
<table><caption>front→references 引用</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>clear/release3/write/write_batch2；slot0,slot1,slot2各6/size2/saved3/victim6</td></tr><tr><td>出</td><td>victim_batches3</td></tr></table>
<table><caption>F/V/B→stage RAM</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>stage_write[_valid]/addr9/data128；stage_read_request/addr9</td></tr><tr><td>出</td><td>stage_write_ready（F，B写无条件消费）；stage_read_grant/data128（读grant后1沿）</td></tr></table>
<table><caption>front→draw 槽映射/快照</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>map_write/address5/slot6；save_read_valid/slot6/field3；save_write_valid/vertex/data128</td></tr><tr><td>出</td><td>save_read_ready/data128；save_write_ready；快照使用clip bank1的vertex14/15</td></tr></table>
<table><caption>draw→vertex 程序/批启动</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>program_write/addr10/data176/scan_enable/scan_addr10；constant_write/addr7/data128；start_valid/entry10；phase_ready；done_ready</td></tr><tr><td>出</td><td>program_scan_data64；start_ready；done_valid/active</td></tr></table>
<table><caption>vertex↔draw 属性/结果</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入vertex</td><td>attr_valid/data128（同步RAM，attr_hold期间保持）</td></tr><tr><td>出vertex</td><td>attr_request/hold/context4/index3；store_valid/context4/index3/data128</td></tr></table>
<table><caption>vertex→source 修改操作数</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>data128/swizzle8/absolute/negate</td></tr><tr><td>出</td><td>data128（组合）</td></tr></table>
<table><caption>V/B→math 共享运算</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/op5/a128/b128/c128/tag14/owner（短通路）；native_valid/op5/a128/b128/c128/tag14/owner；sfu_valid/op2/data32/tag14/owner</td></tr><tr><td>出</td><td>req_ready/phase_ready/vector_ready；resp_valid/data128/tag14（V）；background_vec_valid/data128/tag14及background_rcp_valid/data32/tag14（独立返回）</td></tr></table>
<table><caption>math→native 固定消费</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>clk/rst1；req_valid/op2（MUL/FMA/DP3/DP4）/a128/b128/c128</td></tr><tr><td>出</td><td>req_ready=1；vec_valid/data128（12沿）；dp_valid/data32（16沿）；无返回背压，通用FP32契约不变</td></tr></table>
<table><caption>draw→clip 六面/用户面</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>host_write/write_addr8/write_data128；host_read_valid/addr8/ready；start_valid/size2/user；done_ready</td></tr><tr><td>出</td><td>host_write_done；host_read_accept/valid/data128（复用b_r）；start_ready；done_valid/count4/bank/clipped</td></tr></table>
<table><caption>clip→intersect 对称交点</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>edge_valid/da32/db32；field_valid/a128/b128/last；result_ready</td></tr><tr><td>出</td><td>edge_ready/field_ready；result_valid/data128；math_valid/op5/a128/b128，返回math_valid/data128；clip同一数学子接口</td></tr></table>
<table><caption>draw→post 投影生命周期/原始字段</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>start/count5/first_slot6/slow/extended/user_plane/tex_enable2/scale96/offset96；raw_capture/grant/data128/cache_data128/clip_data128/cache_mask8/source_clip8；next_address32</td></tr><tr><td>出</td><td>ready/done/active/source_clip；raw_request/slot6/field3/return_ready；committed/allocated</td></tr></table>
<table><caption>post→math 两个请求队列</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>出post</td><td>math_valid/op5/a128/b128/c128/tag14；rcp_request_valid/data32/tag14</td></tr><tr><td>入post</td><td>math_ready/rcp_request_ready；vec_valid/data128/tag14；rcp_valid/data32/tag14</td></tr></table>
<table><caption>post→draw metadata/记录</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>出post</td><td>metadata_valid/slot6/data128；record_valid/address32/data256/last</td></tr><tr><td>入post</td><td>metadata_ready；record_ready/done（写响应已回）</td></tr></table>
<table><caption>post→q4 RNE</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/data32</td></tr><tr><td>出</td><td>resp_valid/data32</td></tr></table>
<table><caption>draw→fields cache（R2 B，两个SDP72）</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>wr_en/addr9/data128；rd_enable/addr9</td></tr><tr><td>出</td><td>rd_data128（使能读后一沿返回并持有，支持连续读）</td></tr></table>
<table><caption>draw→area 剔除</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/x0,y0,x1,y1,x2,y2各32/cull_enable/cull_face2/front_cw；resp_ready</td></tr><tr><td>出</td><td>req_ready；resp_valid/area有符号37/discard</td></tr></table>
<table><caption>draw→bbox</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/size2/point_smooth（几何w12[17]）/x0,y0,x1,y1,x2,y2各有符号32；target_width,height各12；scissor_enable/x,y,width,height各12；resp_ready</td></tr><tr><td>出</td><td>req_ready；resp_valid/empty/x0,y0,x1,y1各5</td></tr></table>
<table><caption>post→write 记录写入</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>in_valid/addr32/data256/last；gpu_stop</td></tr><tr><td>出</td><td>in_ready/done/active/quiet；下游冻结G写口</td></tr></table>
<table><caption>top/draw→bin</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>begin_valid/base32/tiles8；append_valid/tile8/item96/pixel32；seal_valid/gpu_stop</td></tr><tr><td>出</td><td>begin_ready/append_ready/seal_ready/done/quiet/idle；下游冻结G写口</td></tr></table>
<table><caption>tech存储端口（仅固定组织，无新增参数）</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>wr_en/addr/data；rd_en（同步SDP）/addr：SDP36=10/36、SDP72=9/72、RF=10/32、SFU scratch=5/32、word16=5/16；cache用512/128；clip用32份64/16；map用32/16</td></tr><tr><td>出</td><td>rd_data为对应数据宽度；同步读1沿、同址旧数据，异步word16由调用端捕获</td></tr></table>
G2-05：64项全相联、FIFO替换（命中不移位）；标签64×32 LUTRAM，输出512×128同步cache（2SDP72）；240tile×64B尾块为4个512×72 SDP（480有效行），每bank单写/单读，半字RMW与原CHECK重叠；元数据55位×256项（1SDP72）。满块先分配下一块，再写当前满块；FRAME_END逐tile写尾块，含空tile首块，等待最后B后才发布槽。
G2-06：1024×176=ISA64+14×wait8，5个SDP36；RF三读副本×4lane=12SDP36，常量与RF不重叠行共享副本1/2。命令顺序等待DRAW完成后才改PROGRAM/CONSTANTS，避免在途常量污染；无版本RAM/旁路。
A新增：2个512×72 SDP共享512×128 stage（双份属性/三批描述符及96图元/14投影context）；32×32 reciprocal LUTRAM；3×64引用bitmap。FIFO victim仅保存真正会覆盖的部分图元源，使用原clip高槽，无新快照RAM。
实测核心D1：预热后中间256个顶点7492拍=29.265625拍/顶点=5.125467M/s@150MHz，达到核心≥5.0M；32批448个真实顶点，1792 STORE，math发射8960/停顿0、空槽4224，14context批均412活动拍。
最终RTL（9c8f70926）完整D1：中间256顶点8999拍=35.152344拍/顶点，满足≤37.9；native/SFU/短通路可同拍各服务一项V/B请求，未增加算术单元。bin_perf对比旧/新320请求/160模型beat，12类延迟完全相等。
D1并行阶段占用F36104、V45320、B54486、post49691拍；B新增10752次math请求，V math停顿0。瓶颈在B/post（B占用54486/整DRAW55367拍），核心独立29.27；尚未分离各子项对中间窗口的占比。阶段占用是重叠计数，不相加。
近64复用网格：384lookup/130miss/254hit=66.145833%；68执行批/64提前封批；52656拍=405.046154拍/新顶点，victim等待17885拍。
常见32×32顶点网格：5766lookup/1024miss/4742hit=82.240721%；75执行批/4提前封批；81838拍=79.919922拍/新顶点，victim等待14036拍。
包级一次通过：python3 verif/block/gpu2_geom/run.py；124命令/11帧/8612个32B写beat/3679个AR事务，与只读Python v2模型530e8cbbe逐字节比较原始/裁剪记录、完整列表和尾块；按独立记录区分配顺序、按帧代际比较允许的并行总线交错。
覆盖：七种图元与strip/provoking、uint16索引/行缓存、64项FIFO回绕及快照数据寿命、flat六面/用户面裁剪、双面扩展、各剔除、scissor/CLEAR、空240tile、槽交替；gpu_stop在AR后及已接受3beat AW后，检查排空、发布/idle次序；另含非16stride/当前属性/跨32B属性/非32B对齐索引、四种点线跨tile边界、负viewport偏移。
逐位单测：新增python3 verif/unit/gpu2_geom_native/run.py，2048请求/前1024 II1/12与16沿/155同拍独立返回通过；通用FP32 vec2048背压仍过；python3 verif/unit/gpu2_geom_datapath/run.py：416指令运算、128正反交点、48生产post投影记录、512bbox；python3 verif/unit/gpu2_geom_vertex/run.py：全ISA/掩码/swizzle/双常量/LOOP1与8、stride2与8、近1023入口；均通过。
性能复现：python3 verif/unit/gpu2_geom_vertex/perf.py（静态编译器只生成wait字节，不生成/比较周期预测）；包级自行调用--emit-only生成同一D1程序及数据。
复用算术：SFU768请求/4411预约，前512密集请求II4，RCP/RSQ/LOG2/EXP2延迟56/79/102/91；FP32 scalar10157/vec2048/align2850/normalization59508均通过。R2各批逐位复验通过；vec2048内含新增12个次正规/抵消/指数差/有符号零边界。
检查：python3 tools/check/verilog_style.py rtl/gpu2/edrv32_gpu2_geom*.v rtl/gpu2/edrv32_gpu2_fp32*.v rtl/gpu2/edrv32_gpu2_sfu*.v fpga/rtl/edrv32_fpga_probe_gpu2_geom_top.v：31文件0警告；在rtl/filelists运行verilator --lint-only -Wall --top-module edrv32_gpu2_geom -f gpu2_geom.f及对应gpu2_probe_geom.f探针均0警告。
资源复现：python3 verif/block/gpu2_geom/resources.py；级数用python3 verif/block/gpu2_geom/timing.py <top>核对全部D/CE/复位/宏口/输出，SRL视作时序；LUT含代理LUTRAM，父子行不可求和。

| 单元（父级含子级） | LUT | FF | APM | DRM | LUTRAM已含 | 普通LUT级 |
|---|---:|---:|---:|---:|---:|---:|
| assemble | 294 | 170 | 0 | 0 | 0 | 6 |
| index | 1703 | 317 | 0 | 0 | 512 | 2 |
| references | 603 | 227 | 0 | 0 | 0 | 3 |
| front | 4290 | 1512 | 0 | 0 | 512 | 6 |
| vertex | 996 | 689 | 0 | 17 | 0 | 4 |
| source | 140 | 0 | 0 | 0 | 0 | 1 |
| math | 18692 | 10482 | 12 | 1 | 304 | 7 |
| native | 11320 | 5889 | 8 | 0 | 0 | 7 |
| fields | 0 | 0 | 0 | 2 | 0 | 0 |
| clip | 1916 | 851 | 0 | 0 | 512 | 4 |
| intersect | 673 | 449 | 0 | 0 | 0 | 3 |
| post | 3050 | 1967 | 0 | 0 | 32 | 7 |
| q4 | 303 | 102 | 0 | 0 | 0 | 5 |
| area | 119 | 45 | 2 | 0 | 0 | 2 |
| bbox | 917 | 630 | 0 | 0 | 0 | 3 |
| bin | 1035 | 818 | 0 | 5 | 0 | 4 |
| write | 277 | 809 | 0 | 0 | 0 | 2 |
| geom整包 | 34556 | 20470 | 14 | 27 | 1368 | 7 |

零周期面积：删除native十个返回queue（160物理LR、80代理LR），post Z两位共28FF，交点opcode从5个保留FF缩为2动态位；相对R3代理整包−259LUT/−77等效FF，最终实际PDS未测；未改叶单元沿用相同RTL测量。

旧分配额geometry8500/6200/8/3已由获批4lane/2SFU结构与R2硬上限取代；bin1035/818/0/5低于原额1800/1600/0/8。G本体硬上限28600LUT/25000FF/14APM/27DRM须以PDS核对，不能将XC7代理LUT与PDS预算直接比较。
最终64694端点，参考最差7/RAM2，0条>7或RAM>2，无组合RAM地址；级数/扇出仅参考。R3面积优化前PDS162.31MHz，区域副本全部保留；RS为ADS对自由运行LZ逻辑的推断，无可靠零资源小修，9条负余量留整GPU复核。
原始日志/资源小JSON：build/grg/remote/；调试根因与修复见docs/debug/2026-11-29-gpu2-geom-pipeline.md；新增RAM使用说明见fpga/ip/ip_ram_gpu2_geom_stage128.md及RF/SFU说明。
未做：可选DRAW_QUAD；点线光栅属于T包；最终面积版实际PDS留整GPU探针；R3满足150MHz设计点，165MHz有9条−0.100..−0.011ns已知余量。A读分发版本D1=47.980469失败，已由获批B取代，当前完整D1=35.152344。

PDS探针：fpga/rtl/edrv32_fpga_probe_gpu2_geom_top.v；gpu2_probe_geom.f；import_probe_gpu2_geom_top.tcl；同名fdc现约束clk_i=6.061ns（165MHz），R2旧约束4.545ns。16组寄存LFSR驱动全部输入；命令/R/B负载在stall时保持，DDR单在途应答跨gpu_stop排空；所有输出先全宽捕获，再16bit区域fold和最终寄存。
最终宏实例数见下表；代理LR1368，R3 PDS实际分布式RAM2081为面积前值；不将删宏容量当作最终PDS净收益。
<table><caption>G包/PDS探针实际IP清单</caption><tr><th>创建说明</th><th>实例/物理资源</th></tr><tr><td>apm_gpu_cascade.md</td><td>head×6 + shift16×6 =12 APM</td></tr><tr><td>apm_gpu2_geom_s18xs18.md</td><td>geom_s18xs18×2 =2 APM</td></tr><tr><td>ip_ram_gpu2_sdp36.md</td><td>SDP36×17 =17 DRM（RF12/PROGRAM5）</td></tr><tr><td>ip_ram_gpu2_sdp72.md</td><td>SDP72×9 =9 DRM（stage2/cache2/tail4/meta1）</td></tr><tr><td>ip_rom_gpu2_sfu.md</td><td>ROM×1 =1 DRM</td></tr><tr><td>ip_ram_gpu2_queue.md</td><td>queue×64 =512代理LR</td></tr><tr><td>ip_lutram_gpu2_sfu_word16.md</td><td>word16×43 =344代理LR</td></tr><tr><td>ip_lutram_gpu2_geom_word16_64.md</td><td>word16_64×32 =512代理LR</td></tr></table>
ROM初始化：python3 -B tools/gpu2/gen_sfu_rom.py生成build/gpu2_sfu/rom.hex（1024行），按ip_rom_gpu2_sfu.md导入工程；其他存储不初始化。
R2各提交、正确识别SRL后的全端点计数、各次D1和未完成项：[时序收敛测量](2026-11-30-rtl-gpu2-geom-timing.md)；结构选择与未实施候选：[设计记录](../design/2026-11-30-gpu2-geom-timing-convergence.md)。
PDS卡118：R1 G本体28803LUT/23752FF/14APM/28DRM、69.6MHz；R2 G本体27687/23926/14/27、143MHz（资源内，频率未达165）；R3 G本体27662/23530/14/27、162.31MHz，WNS−0.100ns@165（设计150已满足）；最终面积版PDS留整GPU。根因见docs/debug/2026-11-30-gpu2-geom-r2-control-fanout.md。
