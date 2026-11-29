# GPU v2 geometry RTL 测量报告（2026-11-29）
依据：gpu-v2-spec v0.29几何条款（后续v0.30/31像素修改不改变本包算术）；包间接口4.1/4.4/4.5保持不变。
提交：5272fb4ae（探针lint）、5e058e76d（命令/几何/边界比较）、bd9619320（14个不同miss/FIFO寿命）、794535c3d（分阶段实测）、e39741d3a（RF/SFU存储替换）；250d7952a（F/V/B流水、共享算术与stage RAM、生产post单测）。
工具：Verilator 5.051 devel、Yosys 0.67+94；GPU150MHz，下面资源/周期表为250d旧基线；PDS卡118及R2修改/工具更正见文末链接，不把旧表当当前验收值。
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
<table><caption>draw→clip 六面/用户面</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>host_write/write_addr8/write_data128；host_read_valid/addr8/ready；start_valid/size2/user；done_ready</td></tr><tr><td>出</td><td>host_write_done；host_read_accept/valid/data128（复用b_r）；start_ready；done_valid/count4/bank/clipped</td></tr></table>
<table><caption>clip→intersect 对称交点</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>edge_valid/da32/db32；field_valid/a128/b128/last；result_ready</td></tr><tr><td>出</td><td>edge_ready/field_ready；result_valid/data128；math_valid/op5/a128/b128，返回math_valid/data128；clip同一数学子接口</td></tr></table>
<table><caption>draw→post 投影生命周期/原始字段</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>start/count5/first_slot6/slow/extended/user_plane/tex_enable2/scale96/offset96；raw_capture/grant/data128；next_address32</td></tr><tr><td>出</td><td>ready/done/active/source_clip；raw_request/slot6/field3/return_ready；committed/allocated</td></tr></table>
<table><caption>post→math 两个请求队列</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>出post</td><td>math_valid/op5/a128/b128/c128/tag14；rcp_request_valid/data32/tag14</td></tr><tr><td>入post</td><td>math_ready/rcp_request_ready；vec_valid/data128/tag14；rcp_valid/data32/tag14</td></tr></table>
<table><caption>post→draw metadata/记录</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>出post</td><td>metadata_valid/slot6/data128；record_valid/address32/data256/last</td></tr><tr><td>入post</td><td>metadata_ready；record_ready/done（写响应已回）</td></tr></table>
<table><caption>post→q4 RNE</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/data32</td></tr><tr><td>出</td><td>resp_valid/data32</td></tr></table>
<table><caption>draw→fields cache（R2 B，两个SDP72）</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>wr_en/addr9/data128；rd_enable/addr9</td></tr><tr><td>出</td><td>rd_data128（使能读后一沿返回并持有，支持连续读）</td></tr></table>
<table><caption>draw→area 剔除</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/x0,y0,x1,y1,x2,y2各32/cull_enable/cull_face2/front_cw；resp_ready</td></tr><tr><td>出</td><td>req_ready；resp_valid/area有符号37/discard</td></tr></table>
<table><caption>draw→bbox</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>req_valid/size2/x0,y0,x1,y1,x2,y2各有符号32；target_width,height各12；scissor_enable/x,y,width,height各12；resp_ready</td></tr><tr><td>出</td><td>req_ready；resp_valid/empty/x0,y0,x1,y1各5</td></tr></table>
<table><caption>post→write 记录写入</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>in_valid/addr32/data256/last；gpu_stop</td></tr><tr><td>出</td><td>in_ready/done/active/quiet；下游冻结G写口</td></tr></table>
<table><caption>top/draw→bin</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>begin_valid/base32/tiles8；append_valid/tile8/item96/pixel32；seal_valid/gpu_stop</td></tr><tr><td>出</td><td>begin_ready/append_ready/seal_ready/done/quiet/idle；下游冻结G写口</td></tr></table>
<table><caption>tech存储端口（仅固定组织，无新增参数）</caption><tr><th>方向</th><th>端口/位宽</th></tr><tr><td>入</td><td>wr_en/addr/data；rd_en（同步SDP）/addr：SDP36=10/36、SDP72=9/72、RF=10/32、SFU scratch=5/32、word16=5/16；fields用512/128或clip256/128；map用32/16</td></tr><tr><td>出</td><td>rd_data为对应数据宽度；同步读1沿、同址旧数据，异步word16由调用端捕获</td></tr></table>
G2-05：64项全相联、FIFO替换（命中不移位）；标签64×32 LUTRAM，输出512×128同步cache（2SDP72）；240tile×64B尾块为4个512×72 SDP（480有效行），每bank单写/单读，半字RMW与原CHECK重叠；元数据55位×256项（1SDP72）。满块先分配下一块，再写当前满块；FRAME_END逐tile写尾块，含空tile首块，等待最后B后才发布槽。
G2-06：1024×176=ISA64+14×wait8，5个SDP36；RF三读副本×4lane=12SDP36，常量与RF不重叠行共享副本1/2。命令顺序等待DRAW完成后才改PROGRAM/CONSTANTS，避免在途常量污染；无版本RAM/旁路。
A新增：2个512×72 SDP共享512×128 stage（双份属性/三批描述符及96图元/14投影context）；32×32 reciprocal LUTRAM；3×64引用bitmap。FIFO victim仅保存真正会覆盖的部分图元源，使用原clip高槽，无新快照RAM。
实测核心D1：预热后中间256个顶点7492拍=29.265625拍/顶点=5.125467M/s@150MHz，达到核心≥5.0M；32批448个真实顶点，1792 STORE，math发射8960/停顿0、空槽4224，14context批均412活动拍。
R2 B（1279ff08d/bfe293ab2）完整D1：中间256顶点8934拍=34.898438拍/顶点，满足≤37.9；native/SFU/短通路可同拍各服务一项V/B请求，未增加算术单元。bin_perf对比旧/新320请求/160模型beat，12类延迟完全相等。
D1并行阶段占用F34129、V45320、B58691、post54990拍；B新增10752次math请求，V math停顿0。瓶颈在B/post（B占用58691/整DRAW59547拍），核心独立29.27；尚未分离各子项对中间窗口的占比。阶段占用是重叠计数，不相加。
近64复用网格：384lookup/130miss/254hit=66.145833%；68执行批/64提前封批；51251拍=394.238462拍/新顶点，victim等待17606拍。
常见32×32顶点网格：5766lookup/1024miss/4742hit=82.240721%；75执行批/4提前封批；77125拍=75.317383拍/新顶点，victim等待9582拍。
包级一次通过：python3 verif/block/gpu2_geom/run.py；107命令/9帧/8278个32B写beat/3585读beat，与只读Python v2模型逐字节比较原始/裁剪记录、完整列表和尾块；按独立记录区分配顺序、按帧代际比较允许的并行总线交错。
覆盖：七种图元与strip/provoking、uint16索引/行缓存、64项FIFO回绕及快照数据寿命、flat六面/用户面裁剪、双面扩展、各剔除、scissor/CLEAR、空240tile、槽交替；gpu_stop在AR后及已接受3beat AW后，检查排空、发布/idle次序；另含非16stride/当前属性/跨32B属性及非32B对齐索引。
逐位单测：python3 verif/unit/gpu2_geom_datapath/run.py：416指令运算、128正反交点、48生产post投影记录、512bbox；python3 verif/unit/gpu2_geom_vertex/run.py：全ISA/掩码/swizzle/双常量/LOOP1与8、stride2与8、近1023入口；均通过。
性能复现：python3 verif/unit/gpu2_geom_vertex/perf.py（静态编译器只生成wait字节，不生成/比较周期预测）；包级自行调用--emit-only生成同一D1程序及数据。
复用算术：SFU768请求/4411预约，前512密集请求II4，RCP/RSQ/LOG2/EXP2延迟56/79/102/91；FP32 scalar10157/vec2048/align2850/normalization59508均通过。RF/SFU存储替换后SFU和核心性能复验通过；A未改这些数值算术单元。
检查：python3 tools/check/verilog_style.py rtl/gpu2/edrv32_gpu2_geom*.v：18文件0警告；在rtl/filelists目录执行verilator --lint-only -Wall --top-module edrv32_gpu2_geom -f gpu2_geom.f：0警告。
资源复现：python3 verif/block/gpu2_geom/resources.py；表值LUT包含LUTRAM，叶物理IP作黑盒，父子行不可求和；格式LUT/FF/APM/DRM/普通LUT级数。

| 单元（父级含子级） | LUT | FF | APM | DRM | LUTRAM已含 | 普通LUT级 |
|---|---:|---:|---:|---:|---:|---:|
| assemble | 294 | 170 | 0 | 0 | 0 | 6 |
| index | 1954 | 317 | 0 | 0 | 512 | 2 |
| references | 603 | 227 | 0 | 0 | 0 | 3 |
| front | 4267 | 1511 | 0 | 0 | 512 | 7 |
| vertex | 1005 | 678 | 0 | 17 | 0 | 5 |
| source | 140 | 0 | 0 | 0 | 0 | 1 |
| math | 17753 | 9377 | 12 | 1 | 380 | 16 |
| fields | 1024 | 0 | 0 | 0 | 1024 | 0 |
| clip | 1754 | 808 | 0 | 0 | 512 | 3 |
| intersect | 616 | 432 | 0 | 0 | 0 | 2 |
| post | 2994 | 1958 | 0 | 0 | 16 | 8 |
| q4 | 303 | 102 | 0 | 0 | 0 | 5 |
| area | 119 | 45 | 2 | 0 | 0 | 2 |
| bbox | 804 | 628 | 0 | 0 | 0 | 3 |
| bin | 1287 | 834 | 0 | 8 | 320 | 4 |
| write | 278 | 809 | 0 | 0 | 0 | 2 |
| draw聚合 | 32875 | 17691 | 14 | 20 | 2452 | 18 |
| geom整包 | 34371 | 19223 | 14 | 28 | 2772 | 19 |
| e397整包基线 | 31454 | 18421 | 14 | 26 | 2748 | 16 |

相对e397：+2917LUT/+802FF/+0APM/+2DRM（LUTRAM+24）；LUT超过估计上沿2000的30%容差2600，超317；协调者msg_bb81d6fdc793已接受，保留当前A，不回退固定游标。
旧分配额geometry8500/6200/8/3、bin1800/1600/0/8已不足容纳批准的4lane/2SFU；bin在旧额内。固定4lane/2SFU及总14APM、存储替换与A新增2DRM已获批；新整包硬上限待协调者真实PDS后定稿。
级数代理最差19（post单元8、math16），超过≤7，未判通过；已过PDS的算术仍需整包PDS定位，RAM→FF≤2、区域根≤8/叶≤16等待实际报告。AW所有者保持至B，19个16bit数据/地址选择叶由4组所有者根同沿驱动，无新增周期。
原始日志/资源小JSON：build/grg/remote/；调试根因与修复见docs/debug/2026-11-29-gpu2-geom-pipeline.md；新增RAM使用说明见fpga/ip/ip_ram_gpu2_geom_stage128.md及RF/SFU说明。
未做：可选DRAW_QUAD；点线光栅属于T包；整包时序未通过。R2硬上限为G本体28600LUT/25000FF/14APM/27DRM和完整D1≤37.9；A读分发版本D1=47.980469失败，已由获批B取代，B时序仍未通过。

PDS探针：fpga/rtl/edrv32_fpga_probe_gpu2_geom_top.v；gpu2_probe_geom.f；import_probe_gpu2_geom_top.tcl；同名fdc约束clk_i=4.545ns。16组寄存LFSR驱动全部输入；命令/R/B负载在stall时保持，DDR单在途应答跨gpu_stop排空；所有输出先全宽捕获，再16bit区域fold和最终寄存。
下表为卡118的旧IP实例清单，不用于R2导入；B将SDP36改17份、SDP72改9份，SFU word16为41份（后续双读口43）、word5为0，clip word16_256为8份，cache不再使用LUTRAM，真实R2数量见最新代理JSON。
<table><caption>G包/PDS探针实际IP清单</caption><tr><th>创建说明</th><th>实例/物理资源</th></tr><tr><td>apm_gpu_cascade.md</td><td>edrv32_apm_gpu2_head×6 + shift16×6 =12 APM</td></tr><tr><td>apm_gpu2_geom_s18xs18.md</td><td>geom_s18xs18×2 =2 APM</td></tr><tr><td>ip_ram_gpu2_sdp36.md</td><td>ip_ram_gpu2_sdp36×25 =25 DRM（RF12/PROGRAM5/bin8）</td></tr><tr><td>ip_ram_gpu2_sdp72.md</td><td>ip_ram_gpu2_sdp72×2 =2 DRM（stage）</td></tr><tr><td>ip_rom_gpu2_sfu.md</td><td>ip_rom_gpu2_sfu×1 =1 DRM</td></tr><tr><td>ip_ram_gpu2_queue.md</td><td>ip_ram_gpu2_queue×74 =592 LUTRAM LUT</td></tr><tr><td>ip_lutram_gpu2_sfu_word16.md</td><td>ip_lutram_gpu2_sfu_word16×39 =312 LUTRAM LUT</td></tr><tr><td>ip_lutram_gpu2_sfu_word5.md</td><td>ip_lutram_gpu2_sfu_word5×4 =12 LUTRAM LUT</td></tr><tr><td>ip_lutram_gpu2_geom_word16.md</td><td>ip_lutram_gpu2_geom_word16×8 =1024 LUTRAM LUT</td></tr><tr><td>ip_lutram_gpu2_geom_word16_256.md</td><td>ip_lutram_gpu2_geom_word16_256×13 =832 LUTRAM LUT</td></tr></table>
ROM初始化：python3 -B tools/gpu2/gen_sfu_rom.py生成build/gpu2_sfu/rom.hex（1024行），按ip_rom_gpu2_sfu.md导入工程；其他存储不初始化。
探针验证：python3 verif/block/gpu2_geom/resources.py edrv32_fpga_probe_gpu2_geom_top：34362LUT/20561FF/14APM/28DRM/LR2772/19级，19级仍未通过；11种叶实例计数与250d裸包全部相同（138个LUTRAM叶）。style生产+探针19文件0警告，探针顶层lint -Wall为0警告；日志resources-probe.log/lint-probe.log及两份含ip_instances的JSON在build/grg/remote。
R2各提交、正确识别SRL后的全端点计数、各次D1和未完成项：[时序收敛测量](2026-11-30-rtl-gpu2-geom-timing.md)；结构选择与未实施候选：[设计记录](../design/2026-11-30-gpu2-geom-timing-convergence.md)。
PDS卡118的G本体28803LUT/23752FF/14APM/28DRM，69.6MHz；R2尚未送PDS，不宣称0超限或预算通过。
