# GPU v2 tile RTL（开发中，尚未完成包级验收）

依据gpu-v2-spec v0.36、包接口4.2–4.7；Verilator 5.051 devel、Yosys 0.67+94。
目标PG2L200H-6，设计150MHz/PDS约束165MHz；B①替换开发中，G-RT未完成；下列旧setup实测保留作对照。
提交：`1c065785e` 光栅；`b269989d2` 解码/过滤/mip；`aa88848cd` 初版P18。
`da33008ec` N48/80bank；`25e0880a9` 乘积；`a4d836275` 缩位；`162152edf` BF对齐；`0771fce14` 舍入；`827aaddf0` v0.30。
`db625cfb7` 整数量化；`6334e23a3` 列表；`98b01b9a1` P18倒数；`3307f62b0` U/V。
`1ed9995a8` 种子DRM；`1cd24cee1` log；`1c9aae844` 差分；`5c4eb95e4` 窄窗口；`8846bd1e4` quad LOD；`4cc34e0a1` RCP64。
`4df3ce32b` Q31；`7c8adb5e1` pack48；`849b09ea0` 透视；`7d80ad2a1`/`672ff7526` 寻址；
`b20721cf5` mip混合；`47af9ae3f` 索引；`40eed5fc9` cache RAM；`4554c0922` 读调度；`fb1f90b58` 共享地址；`4522c7337` 完整cache子块。
`d8facfae5` N48源key；`6b6317c62` 4池/80bank；`580c808b2` 几何；`88c4c68b6` 系数RAM；`9ac62231e` FP32行；`25becf0ff` 顶点cache；`fc467f33f` 插值。
`ced5a2c77` 步进；`f55833853` 采样；`81cd04f0c` 偏移；`ff0fe3ac5` T包；`5d85a5f32` 参数；`fea62e4a6` 写树；`02bb2b898`/`00dbb793f` 包测；`09c74a22d`/`262e86500` setup；`395be8924` diamond独立核。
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
| quantize / depth / offset | T/e→PRIMARY/雾；偏移包mode3/A112/B24→深度；O+1/2流式23×64位 | 3/6拍II1；偏移复用第4乘法池 |
| texture_address / cache | P18→4tap地址；16批次、4bank×4way、FIFO替换、同线合并 | 寻址6拍；cache正常命中2pixel/拍 |
| decode/filter/mip / sampler | 8格式/5base；16计划、16地址批、64输出token、双lane过滤/mip混合 | 双线性2、三线性1 pixel/拍 |
G2-08已改B①：固定流水、10在途；setup硬额13000LUT/8000FF/30APM/7DRM，公共前端与顶层替换尚在开发。
B①独立fixed_plane：8192行全部逐位PASS，另124行stop丢弃后重发，4次stop，65拍/II2；风格/lint零告警。
RTL无DDR/无外部停顿512引用，中间256次：11/16属性9463/13735拍=4.058/2.796M/s@150；首系数335/490拍，仍未达5M；`setup-dense512.log`。
退休间隔平均36.965/53.652拍，P95=64/114、P99=85/116、max=89/120；超过30拍的正气泡平均10.094/30.305拍（155/107个间隔），未作周期模型。
| 数据通路/前端测试 | 结果（均逐位模型比对） |
|---|---|
| raster / filter | PASS，42×2048对/4401过滤+10240解码+2160 MIN/MAG/mip |
| normalize / relocate / quantize / interpolate / diamond | PASS，4731/4552/4960/196608对；diamond另51040对/102080lane，同v0.34有理模型；含边界/八象限/零长/大平移 |
| setup_area / pack48 | PASS，6629/25632；全部64种子、FP32入站融合、共同指数、同第4沿写 |
| normalize48 / multiply / add | PASS，4810/8305/6192；4/6/2沿、旧值碰撞；另4172个Q31结果同第6沿 |
| inverse18_pair / coordinates18 / subtract18 / lod_log / lod_quad | PASS，262145对及完整积/5096/9302/36097/4099；一般正负Q、Q16半值 |
| block/gpu2_tile/perspective | PASS，1026 quad/2052对；dense512对/512拍，背压/槽回绕/3阶段stop立即重启 |
| block/gpu2_tile/list | PASS，167任务/1077条目/266突发；背压、长链、空tile、4阶段stop |
| texture_address / mip_mix | PASS，8776地址流水+92520 mip/tap地址+9984轴/13312 mip混合；读调度20000批 |
| cache_index / cache_memory | PASS，262155地址×3容量；64/128/192KiB分别36864/69632/102400读word |
| block/gpu2_tile/cache | PASS，3容量各932接收/908比对/24停止丢弃；FIFO定向回填计数、背压、失效、4阶段stop |
| 原gpu2_setup / setup_math / geometry / setup | PASS，3458/39三角形/780边界；math/geometry112×11/16；setup512×11/16、5632/8192系数；3零面积、2偏移乘积 |
| vertex_rows / vertices | PASS，1280行；512引用/5456行、8种flat/双面/CW、同set pin冲突、升级96B、stop排空；721AR/1802R |
| depth / offset | PASS，1760包/14080深度；1942偏移包/15536最终深度/1812原生乘积，含极值/抵消 |
| sampler | PASS，482状态/8768对；8格式/5base/全部MIN-MAG、门限、失效、4阶段stop重启；双线性II1/三线性II2 |
| package | PASS，4975/4303/4303项同DDR逐字段；96格式/MIN/MAG、改写后失效、4阶段stop；主fixture1106837拍/211列表AR/29纹理AR，首片元冷349/停止后348 |
复现：各`verif/unit/gpu2_tile_*/run.py`、`verif/block/gpu2_tile/*/run.py`及`tools/gpu2/run_probe.py setup`；风格/lint均0告警。
完整T双线性1792对：原生RGBA8同line单/双1792/3584拍=2/1pixel/拍；跨line3584/7168拍=1/.5，未达目标；日志`tile-package-throughput.log`/`tile-package-aligned-native.log`。
| 单元 | Yosys LUT6/FF/APM/DRM | 泛用LUT6 ltp级 |
|---|---|---:|
| list / raster / interpolate / vertices | 333/658/0/0；819/538/0/0；4742/3348/0/0；2785+128估算LR/1531/0/2 | 8 / 16 / 26 / 10 |
| relocate / normalize（窄窗口） / normalize48 | 1309/810/0/0；324/178/0/0；713/258/0/0 | 22 / 13 / 17 |
| setup_area / diamond独立核 | 272/150/0/0；770/0/0/0（尚未接T） | 8 / 15 |
| multiply / add / pack48 | 218/285/6/0；1343/176/0/0；462/204/0/0 | 22 / 28 / 10 |
| inverse18_pair / coordinates18 / perspective | 571/1068/4/1；533/513/2/0；6437+416估算LR/5457/8/1 | 10 / 9 / 13 |
| subtract18 / lod_log / lod_quad | 471/358/0/0；279/163/0/0；2829/1949/0/0 | 9 / 7 / 9 |
| quantize / decode | 738/161/0/0；80/0/0/0 | 26 / 2 |
| filter / mip / mip_mix | 530/653/20/0；46/19/0/0；119/36/8/0 | 14 / 5 / 9 |
| 寻址 / cache_data64 / cache_tags64 | 949+16LR/683/0/0；500/24/0/16；5+1296LR/162/0/0 | 9 / 3 / 2 |
| cache完整64（含data） / cache_reads | 6313+1696估算LR/2537/0/16；775/0/0/0 | 10 / 7 |
命令`synth -top <单元> -flatten -lut 6; stat; ltp -noff`；vertices另加`-noshare`；APM/ROM包装`read_verilog -lib`。
APM/DRM为包装实例数，真实PDS待测；泛用ltp含进位链/黑盒路径，不能据此宣称≤7普通LUT通过。
v0.30重定位增480 LUT/217 FF、4拍/ltp22不变；`v28_accumulator.py`证明helper在signed61使LOD -1280→2303。
fixed_plane代理9154逻辑LUT+448估算LR/5427FF/24APM/0DRM，含进位15级/phase扇出654；均仅参考，时序以165MHz PDS为准；
perspective5500/6000/12/1、texture7500/6200/76/1、texture_ram600/450/0/16仍为硬额。
仍需吞吐/资源收敛；整T原生APM88/DRM19/分布RAM206；完整setup代理ABC超时900秒，未获LUT值；点线尚未接T，smooth尚未实现。
完整T（含helper、停止后热cache）：tag miss203/1756124=0.01156%；PERF14 miss42/612顶点引用，hit93.1373%；每tile接收同拍清顶点valid。
协调者批准保留12路II1插值/4导数，T顶层后先通知P冒烟，再整T包PDS统一裁定raster/perspective/cache/setup额。
G2-10：默认64KiB/4bank/64B/4way FIFO；同线在途合并；标签含存储布局位，身份只取DDR地址。
3容量正常命中均512批/512拍=2pixel/拍；格式重解释的bank冲突约2拍/批，结果不变；此非完整采样率。
fixture普通tag miss：64/128为313/2285=13.6980%，192为313/2287=13.6861%；各75分配/74AR，排除victim；`cache-block-registered.log`。
跨line每单纹理1792批需7168次tag查询、3584个服务拍，tag部分授权1792、bank部分授权0：瓶颈为按lane重复查line；格式重解释另使双纹理5376拍（bank部分授权1792），`tile-package-aligned-reinterpret.log`。
全局bank请求寄存边界增加1拍首命中延迟，保持II1；RAM后另捕获256bit，分开way选择与8tap返回路由。
资源复现`python3 verif/block/gpu2_tile/{cache/resources,package/probe_resources}.py`；整T日志`build/grt/tile_probe_counts/yosys.log`。
cache代理8009LUT含1696估算LR，扣data500后7509，尚未计寻址/过滤；ltp10为选槽→tap掩码，未达到≤7。
卡119探针86c4e13f5：6670LUT/2533FF/16DRM/1014分布式RAM，WNS−2.026ns=152.2MHz，未达220MHz。
142条tap_state→队列地址7–8级、57条lookup→tag地址6级；整T卡120在`f2aacb061`后仍报case→ROM→DPRAM浮空DIA；协调者试fdc syn_romstyle=logic/syn_ramstyle=registers，暂缓case改写。
