# GPU v2 tile RTL（开发中，尚未完成包级验收）

依据gpu-v2-spec v0.30、包接口4.2–4.7；Verilator 5.051 devel、Yosys 0.67+94。
目标PG2L200H-6；仅子块实测，无完整T包结果，不表示G-RT完成。
提交：`1c065785e` 光栅；`b269989d2` 解码/过滤/mip；`aa88848cd` 初版P18。
`da33008ec` N48与80bank；`25e0880a9` 乘积直写；`a4d836275` 光栅缩位。
`162152edf` BF对齐/零值；`0771fce14` 共用舍入/取负；`827aaddf0` v0.30扩位。
`db625cfb7` 整数量化；`6334e23a3` 列表；`98b01b9a1` P18倒数；`3307f62b0` U/V。
`1ed9995a8` 种子DRM；`1cd24cee1` log；`1c9aae844` 差分；`5c4eb95e4` 窄窗口；`8846bd1e4` quad LOD；`4cc34e0a1` RCP64。
`4df3ce32b` Q31；`7c8adb5e1` pack48；`849b09ea0` 透视；`7d80ad2a1`/`672ff7526` 寻址；
`b20721cf5` mip混合；`47af9ae3f` 索引；`40eed5fc9` cache RAM；`4554c0922` 读调度；`fb1f90b58` 共享地址；`4522c7337` 完整cache子块。
`d8facfae5` N48源key；`6b6317c62` 4池/80bank；`580c808b2` 几何；`88c4c68b6` 系数RAM；`9ac62231e` FP32行；`25becf0ff` 顶点cache；`fc467f33f` 插值。
| 包内单元 | 内部接口/结构 | 已测时序 |
|---|---|---|
| list | tile任务→按序(kind,provoking,3地址)；64B列表读，1在途 | 块链接/顺序/stop通过 |
| raster | 三边起值/步长/top-left→偶对齐2×1坐标、覆盖、last | 逐2×2组先上后下，双lane II1 |
| relocate | S/gx/gy signed48、相对tile差unsigned7→S′ signed62 | 4拍 II1 |
| perspective / normalize | 六T/e→两lane U/V+λ/单位/tag；32 quad credits | 首对45拍，II1；N62核4拍 |
| normalize48 / setup_area | signed82→m48/e；positive37面积→Q31 m/种子/物理指数 | 第4沿写scratch，II1 |
| multiply | signed49×signed33、两指数→完整82位积/e | 第6沿写，6 APM/池 |
| add/align48/pack48 | raw82减、共同指数差分、三guard BF加/共同指数R | 第2/4沿写；单零保留原BF |
| banks | 80×16×92；bank=context×8+属性槽×2+字段bank | 每bank一级无使能读寄存 |
| setup / vertices | 10上下文×4活动属性，29操作DAG；64项/16set/4way FIFO、2 DRM | 系数按序回收；顶点pin至末行/零面积 |
| inverse18_pair / coordinates18 | 两P18 Q→倒数→两lane U/V；共享种子DRM | 14/7拍，2 sample/拍 |
| subtract18 / lod | 三guard差分→Q16舍入→Q8 λ；四helper聚合 | 8/17拍，pair II1 |
| quantize | signed62 T/e→UNORM8/D16/D24/雾Q12 | 3拍 II1；PolygonOffset待接 |
| texture_address / cache | P18→4tap地址；16批次、4bank×4way、FIFO替换、同线合并 | 寻址6拍；cache正常命中2pixel/拍 |
| decode/filter/mip | 8内部格式展开；4tap+fx/fy；λ/MIN/MAG→级别 | 组合/9拍/1拍，流水均II1 |
G2-08 A已批准：80bank一级读7360 FF，算术首级承担捕获，末级寄存吸收入RAM写沿。
原读+捕获14720 FF；FF硬额待7360加完整核/控制实测后重定，LUT按3680 LUTRAM加逻辑核对。
RTL无DDR setup：11/16属性稳态3485/92、4977/92拍，约3.960/2.773M/s@150，11属性未达5M目标。
首个系数读出336/493拍、最大退休间隔183/316拍；完整首片元仍未测；日志`build/grt/setup-block.log`。
| 数据通路/前端测试 | 结果（均逐位模型比对） |
|---|---|
| raster / filter | PASS，42×2048对/4401过滤+10240解码+2160 MIN/MAG/mip |
| normalize / relocate / quantize / interpolate | PASS，4731/4552/4960/196608对；含4096 viewport/helper溢出、64行切换/停顿 |
| setup_area / pack48 | PASS，6629/25632；全部64种子、FP32入站融合、共同指数、同第4沿写 |
| normalize48 / multiply / add | PASS，4810/8305/6192；4/6/2沿、旧值碰撞；另4172个Q31结果同第6沿 |
| inverse18_pair / coordinates18 | PASS，262145对+262145完整积/5096组一般正负Q |
| subtract18 / lod_log / lod_quad | PASS，9302/36097/4099；指数差0..800、Q16半值、全部log索引 |
| block/gpu2_tile/perspective | PASS，1026 quad/2052对；dense512对/512拍，背压/槽回绕/3阶段stop立即重启 |
| block/gpu2_tile/list | PASS，167任务/1077条目/266突发；背压、长链、空tile、4阶段stop |
| texture_address / mip_mix | PASS，8776地址流水+92520 mip/tap地址+9984轴/13312 mip混合；读调度20000批 |
| cache_index / cache_memory | PASS，262155地址×3容量；64/128/192KiB分别36864/69632/102400读word |
| block/gpu2_tile/cache | PASS，3容量各932接收/908比对/24停止丢弃；FIFO定向回填计数、背压、失效、4阶段stop |
| 原gpu2_setup | PASS，3458向量/39三角形/780整数边界；4/6/4拍 |
| setup_math / setup_geometry / setup | PASS，各112三角形×11/16属性、1232/1792系数；完整逆面积/边函数、上下文回绕、3个零面积 |
| vertex_rows / vertices | PASS，1280行；512引用/5456行、8种flat/双面/CW、同set pin冲突、升级96B、stop排空；721AR/1802R |
复现：各`verif/unit/gpu2_tile_*/run.py`、`verif/block/gpu2_tile/*/run.py`及`tools/gpu2/run_probe.py setup`；风格/lint均0告警。

| 单元 | Yosys LUT6/FF/APM/DRM | 泛用LUT6 ltp级 |
|---|---|---:|
| list / raster / interpolate / vertices | 333/658/0/0；819/538/0/0；4742/3348/0/0；2923+128估算LR/1531/0/2 | 8 / 16 / 26 / 11 |
| relocate | 1309/810/0/0 | 22 |
| normalize（窄窗口） / normalize48 | 324/178/0/0；713/258/0/0 | 13 / 17 |
| setup_area | 272/150/0/0 | 8 |
| multiply / add / pack48 | 218/285/6/0；1343/176/0/0；462/204/0/0 | 22 / 28 / 10 |
| inverse18_pair / coordinates18 / perspective | 571/1068/4/1；533/513/2/0；6437+416估算LR/5457/8/1 | 10 / 9 / 13 |
| subtract18 / lod_log / lod_quad | 471/358/0/0；279/163/0/0；2829/1949/0/0 | 9 / 7 / 9 |
| quantize / decode | 738/161/0/0；80/0/0/0 | 26 / 2 |
| filter / mip / mip_mix | 530/653/20/0；46/19/0/0；119/36/8/0 | 14 / 5 / 9 |
| 寻址 / cache_data64 / cache_tags64 | 949+16LR/683/0/0；500/24/0/16；5+1296LR/162/0/0 | 9 / 3 / 2 |
| cache完整64（含data） / cache_reads | 6313+1696估算LR/2537/0/16；775/0/0/0 | 10 / 7 |
命令`synth -top <单元> -flatten -lut 6; stat; ltp -noff`；APM/ROM包装用`read_verilog -lib`。
APM/DRM为包装实例数，真实PDS待测；泛用ltp含进位链/黑盒路径，不能据此宣称≤7普通LUT通过。
v0.30重定位增480 LUT/217 FF、4拍/ltp22不变；`v28_accumulator.py`证明helper在signed61使LOD -1280→2303。
资源尚非完整分配额验收：setup4300/5400/32/2已按A待重定；raster3300/4300/0/0（含插值代理5561 LUT超额）、
perspective5500/6000/12/1、texture7500/6200/76/1、texture_ram600/450/0/16仍为硬额。
仍需setup吞吐优化、状态/完整采样/PolygonOffset/顶层/PERF、同DDR期望片元流包测；完整单双纹理率未测。
顶点cache每tile接收同拍清有效位，16x32 tag读地址直接来自set寄存器；命中率/PERF14待完整T测；点线尚未接入。
透视资源复现`yosys -s build/grt/perspective.ys`；协调者批准保留4导数/规格吞吐，5500硬额待完整T功能提交后PDS核对。
G2-10：默认64KiB/4bank/64B/4way FIFO；同线在途合并；标签含存储布局位，身份只取DDR地址。
3容量正常命中均512批/512拍=2pixel/拍；格式重解释的bank冲突约2拍/批，结果不变；此非完整采样率。
fixture普通tag miss：64/128为313/2285=13.6980%，192为313/2287=13.6861%；不含victim复读。
各容量75分配/74 AR（1次未接受AR被stop取消）；日志`build/grt/cache-block-registered.log`。
全局bank请求寄存边界增加1拍首命中延迟，保持II1；RAM后另捕获256bit，分开way选择与8tap返回路由。
cache资源复现`python3 verif/block/gpu2_tile/cache/resources.py`，日志`build/grt/cache_resources/yosys.log`。
cache代理8009LUT含1696估算LR，扣data500后7509，尚未计寻址/过滤；ltp10为选槽→tap掩码，未达到≤7。
卡119探针86c4e13f5：6670LUT/2533FF/16DRM/1014分布式RAM，WNS−2.026ns=152.2MHz，未达220MHz。
142条tap_state→队列地址7–8级、57条lookup→tag地址6级；完整T先集成，之后按协调者指示ask cache结构，硬额未放宽。
