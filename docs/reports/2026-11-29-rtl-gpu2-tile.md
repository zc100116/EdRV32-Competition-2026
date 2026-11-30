# GPU v2 tile RTL（开发中，G-RT尚未完成）

依据gpu-v2-spec v0.36、包接口4.2–4.7/G2-08 B①；Verilator 5.051 devel、Yosys 0.67+94。
目标PG2L200H-6，设计150MHz/PDS约束165MHz；本提交接入批准的全局两line查重，公共T端口未改。
提交：ff0fe3ac5 初版T；395be8924 独立diamond；2b5781322 固定属性算术；2791f4ec4 固定setup/RF/私有握手。
量化窄窗口e332e123d；历史提交见git log；Python/C模型只读；原动态setup_math/geometry未再例化。

| 包内单元 | 内部接口/结构 | 时序 |
|---|---|---|
| frontend/list | tile任务→顺序kind/provoking/3地址；64B列表读；状态/clear转地址 | 背压/stop |
| vertices | 地址→位置header/FP32属性96位；64项/16set/4way FIFO，2 DRM | 新私有header_ready/source_last |
| setup | 10有序context；source48/BF；固定流水，无任意算术口交叉开关 | 11属性30拍，16属性32拍 |
| fixed_front | header→orientation/geometry/inverse；1乘/1ADD/RCP64 | 9/38/42拍；30/32拍帧 |
| fixed_plane | context/attribute/last+3×FP32→S/gx/gy signed48/e10 | 65拍II2；4乘/3ADD/4N48/4PACK |
| sources/planes/headers | 3 FP32列/154位平面/197位几何；SDP72分别3/3/1 DRM | header三word，head/next预取 |
| fixed_rf | 固定地址16×32/64×32技术RAM；几何每context存一次 | 读1拍，数据不复位 |
| raster/interpolate/relocate | 三边/top-left、12路T/e→偶对齐2×1；signed62重定位 | II1；重定位4拍 |
| perspective/LOD | 六T/e→两lane U/V/quad λ；helper参与不发出 | pair II1；32 quad credits |
| quantize/depth/offset | T/e→PRIMARY/雾/深度；偏移共享front乘法器 | 3/6拍II1；偏移答复≤39拍 |
| sampler/address/cache | 16计划/16地址批/64token；8格式/5base；8tap全局最多两line合并查tag | 两tag口，寻址6拍，无新增流水拍 |

G2-08：512引用、无DDR/外部停顿，中间256次11/16属性7680/8192拍，服务率5.000/4.6875M次/s@150。
平均/max/P95/P99退休间隔分别30/30/30/30与32/32/32/32，相对各自目标正气泡均0；首系数161/171拍。
5632/8192系数、3零面积、各2偏移乘积逐位PASS；旧动态setup为36.965/53.652拍、首335/490拍。
fixed_front 514 header/1024乘积、4次stop、丢弃8 header/4乘积PASS；fixed_plane 8192行、124重发、4次stop PASS。

| 测试 | 逐位模型结果 |
|---|---|
| 已通过vertices | PASS：512引用/5456行、721 AR/1802 R；flat/双面/CW、pin冲突、升级/stop |
| 本轮package | 三fixture 4975/4303/4303项PASS；同DDR逐字段、96格式/过滤组合、失效、4阶段stop |
| 本轮package时序 | 1068268/41764/43738拍，首片元均264拍（较e332e123d多1拍）；列表AR211/51/51、纹理AR29/28/26 |
| 已通过算术 | N48/乘/ADD 4810/8305/6192，面积6629、pack25632、重定位4552；量化18448组PASS，3拍II1 |
| 已通过光栅/纹理 | 光栅42×2048对；过滤4401/解码10240；寻址8776+92520；cache三容量各908比对 |
| 已通过透视/LOD | 1026 quad/2052对，dense512对/512拍；倒数262145对，log36097/quad4099 |
| 已通过其他 | 深度14080/偏移15536、采样8768对；独立diamond51040对/102080lane，尚未接T |
setup复现：分别运行python3 verif/block/gpu2_tile/{fixed_front,fixed_plane,setup,vertices}/run.py。
本轮复现：分别运行python3 verif/block/gpu2_tile/{cache,package}/run.py，三容量cache及三fixture逐位PASS。
其余复现各verif/unit/gpu2_tile_*/run.py及对应block目录；本轮相关顶层lint和全部69个tile RTL风格检查均0告警。
本轮日志build/grt/{cache-two-line,package-two-line}.log；量化18448组见quantize-window.log，setup替换旧日志保留。
量化保留完整86位缩放积，寄存后分类高位溢出，仅移动结果+guard窗口；R后饱和，舍入点不变，不串odd加法后优先编码。

| 当前单元 | logic LUT6+估算LR / FF / APM / DRM | 级数/最大扇出参考 |
|---|---|---|
| 完整T | 55495+3528/32277/94/26；联合实测较e332e123d增490 LUT/16 FF（独立候选原估增467） | 15/1656 |
| setup（含全部子单元） | 11809+720 /7645/30/7；额13000/8000/30/7，余471 LUT/355 FF | 15/718 |
| fixed_front / fixed_plane | 1951+256/1320/6/0；9148+448/5492/24/0 | 6/246；15/716 |
| frontend / vertices / fragments | 568/1093/0/0；3378+128/1535/0/2；26+160/324/0/0 | 5/284；11/259；2/16 |
| draw（含全部子单元） | 39952+2520/21791/64/17；较e332e123d增29 LUT/16 FF；下面不重复相加 | 13/1656 |
| sampler（含cache） | 11886+1576/6562/56/16；texture+ram额8100/6650/76/17，超5362 LUT | 13/1043 |
| cache | 7084+1048/2565/0/16；已包含于sampler；较e332e123d增310 LUT/16 FF | 13/1044 |
| perspective | 7330+240/5468/8/1；额5500/6000/12/1，代理超2070 LUT | 10/196 |
| quantize_pair | 6748/2137/0/0；较2791f4ec4省1473 LUT/15 FF；未入预算5.2k（旧PDS） | 8/411 |
| interpolate / raster | 5584/3348/0/0；1054/538/0/0；合6638比raster额3300超3338 | 8/1128；8/408 |
资源复现：python3 verif/block/gpu2_tile/fixed_plane/resources.py <单元名>，官方filelist、原生宏黑盒。
流程synth -flatten -noshare -noabc; abc -lut 6 -script "+strash; if -K 6"；LR按位宽/深度估算并计入对额LUT。
build/grt/<单元>_resources/{run.ys,yosys.log,counts.json}记录路径/扇出；含进位，仅参考，不设频率或级数门限。
已列T全部一级与>5k二级；本轮重测cache/sampler/draw/whole；量化沿用e332e123d，其余未改模块2791f4ec4。
全T原生宏package/probe_resources.py：94 APM/26 DRM/157 LUTRAM实例；复用已有SDP72，无新IP种类。
本轮无165MHz PDS；旧卡120 setup94856/draw29171 LUT不能与本轮泛用LUT6作同口径差值。
旧PDS perspective5355≤5500、sampler10070>8100、raster+interpolate3446>3300；新旧口径分别报告，超额交协调者。

G2-10：64KiB/4bank/64B/4way FIFO；同线在途合并；标签存布局位，身份仅DDR地址。
完整T三fixture tag miss106/890479=0.01190%、122/37359=0.32656%、98/37359=0.26232%。
主fixture顶点miss42/612、hit93.1373%；每tile接收清顶点valid；三容量cache各75分配/74AR、908逐位核对PASS。
cache三容量tag miss/query为223/1582、222/1582、223/1584（排除victim）；按全局查重后的真实查询计数。
1792对原生同line单/双纹理1792/3584拍=2/1pixel/拍；跨line1792/5376拍，单纹理2、双纹理2/3pixel/拍。
格式重解释双纹理仍5376拍=2/3pixel/拍；重解释bank冲突保留；无新增流水拍，首包实际代价+1拍已获用户接受。
未做：165MHz PDS、点线及smooth接入；模型表已就绪；跨line双纹理峰值仍不足1pixel/拍。
用户选择全局两line查重；固定bank/单lane插值不采用；本轮提交后冻结，ask申请卡120第2轮165MHz；G-RT尚未完成。
