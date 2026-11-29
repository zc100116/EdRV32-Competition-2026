# GPU v2 tile RTL（开发中，尚未完成包级验收）

依据gpu-v2-spec v0.30、包接口4.2–4.7；Verilator 5.051 devel、Yosys 0.67+94。
目标PG2L200H-6；本报告为子单元实测，尚无完整T包/PDS结果，不表示G-RT完成。
提交：`1c065785e` 光栅；`b269989d2` 解码/过滤/mip；`aa88848cd` 初版P18。
`da33008ec` N48与80bank；`25e0880a9` 乘积直写；`a4d836275` 光栅缩位。
`162152edf` BF对齐/零值；`0771fce14` 共用舍入/取负；`827aaddf0` v0.30扩位。
`db625cfb7` 整数量化；`6334e23a3` 列表；`98b01b9a1` P18倒数；`3307f62b0` U/V。
`1ed9995a8` 双读种子DRM；`1cd24cee1` LOD舍入/log；`1c9aae844` P18差分。
`5c4eb95e4` P18窄窗口；`8846bd1e4` 完整quad LOD；后续包集成仍在进行。

| 包内单元 | 内部接口/结构 | 已测时序 |
|---|---|---|
| list | tile任务→按序(kind,provoking,3地址)；64B列表读，1在途 | 块链接/顺序/stop通过 |
| raster | 三边起值/步长/top-left→偶对齐2×1坐标、覆盖、last | 逐2×2组先上后下，双lane II1 |
| relocate | S/gx/gy signed48、相对tile差unsigned7→S′ signed62 | 4拍 II1 |
| normalize | signed62 T/e→{e10,sign,mag18}，26位字节窗口 | 4拍 II1 |
| normalize48 | signed82/e→(m48,e10)，末级由scratch RAM采样 | 第4沿写；无新值旁路 |
| setup_area | positive37面积→Q31 m、RCP64转Q31种子、物理指数 | 第4沿写scratch，II1 |
| multiply | signed49×signed33、两指数→完整82位积/e | 第6沿写，6 APM/池 |
| add/align48 | raw82减、共同指数差分、三guard BF加 | 第2沿写；单零保留原BF |
| banks | 80×16×92；bank=context×8+属性槽×2+字段bank | 每bank一级无使能读寄存 |
| inverse18_pair | 两P18 Q→两倒数；一张1024×18双读种子DRM | 14拍，2 sample/拍 |
| coordinates18 | P18 S/T、倒数Q→P18 U/V；两个APM | 7拍 II1 |
| subtract18 | 两P18→三guard差分；零值由指数选择处理 | 8拍 II1 |
| lod_log | 最大P18绝对导数→Q16舍入→signed Q8 λ | 核5拍；四边聚合后底行输入起17拍，pair II1 |
| quantize | signed62 T/e→UNORM8/D16/D24/雾Q12 | 3拍 II1；PolygonOffset待接 |
| decode/filter/mip | 8内部格式展开；4tap+fx/fy；λ/MIN/MAG→级别 | 组合/9拍/1拍，流水均II1 |

G2-08 A已批准：80bank一级读7360 FF，算术首级承担捕获，末级寄存吸收入RAM写沿。
原读+捕获14720 FF；FF硬额待7360加完整核/控制实测后重定，LUT按3680 LUTRAM加逻辑核对。
静态比较（非RTL性能）：11/16属性A=29.725490/43.945098拍，首包272/404拍，
150MHz服务率5.046174/3.413350M/s；B3=30.407843/44.250980，C=30.478431/45.309804拍。
若额外独立写拍，A=31.015686/44.580392，11属性不达5M；完整RTL平均/尾部气泡仍未测。
脚本/布局/日志：`build/grt/{compare_banks.py,bank-comparison.md,bank_*-yosys.log}`。

| 数据通路/前端测试 | 结果（均逐位模型比对） |
|---|---|
| raster / filter | PASS，42×2048对/4401过滤+10240解码+2160 MIN/MAG/mip |
| normalize / relocate / quantize | PASS，4731/4552/4960；含4096 viewport/helper溢出用例 |
| setup_area | PASS，6629面积，全部64种子索引，第4沿写、6613旧值碰撞 |
| normalize48 / multiply / add | PASS，4810/4145/6192；直接RAM写4/6/2沿、旧值碰撞 |
| inverse18_pair / coordinates18 | PASS，262145对+262145完整积/5096组一般正负Q |
| subtract18 / lod_log / lod_quad | PASS，9302/36097/4099；指数差0..800、Q16半值、全部log索引 |
| block/gpu2_tile/list | PASS，167任务/1077条目/266突发；背压、长链、空tile、4阶段stop |
| 原gpu2_setup | PASS，3458向量/39三角形/780整数边界；4/6/4拍 |

复现：独立仿真目录运行各`verif/unit/gpu2_tile_*/run.py`、`verif/block/gpu2_tile/list/run.py`；
原探针`tools/gpu2/run_probe.py setup`；原始日志`build/grt/*.log`；已提交RTL风格/lint均0告警。

| 单元 | Yosys LUT6/FF/APM/DRM | 泛用LUT6 ltp级 |
|---|---|---:|
| list / raster | 333/658/0/0；819/538/0/0 | 8 / 16 |
| relocate | 1309/810/0/0 | 22 |
| normalize（窄窗口） / normalize48 | 324/178/0/0；713/258/0/0 | 13 / 17 |
| setup_area | 272/150/0/0 | 8 |
| multiply / add | 185/285/6/0；1343/176/0/0 | 21 / 28 |
| inverse18_pair / coordinates18 | 571/1068/4/1；533/513/2/0 | 10 / 9 |
| subtract18 / lod_log / lod_quad | 471/358/0/0；279/163/0/0；2829/1949/0/0 | 9 / 7 / 9 |
| quantize / decode | 738/161/0/0；80/0/0/0 | 26 / 2 |
| filter / mip | 530/653/20/0；46/19/0/0 | 14 / 5 |

命令`synth -top <单元> -flatten -lut 6; stat; ltp -noff`；APM/ROM包装用`read_verilog -lib`。
APM/DRM为包装实例数，真实PDS待测；泛用ltp含进位链/黑盒路径，不能据此宣称≤7普通LUT通过。
v0.30重定位旧→新：829/593→1309/810 LUT/FF，实增480 LUT、217 FF（结构估算270 FF）；
4拍/ltp22不变，日志`relocate{60,62}-yosys.log`；P18窄窗口较初版省74 LUT、15 FF，4拍不变。
合法4096 viewport反例及范围证明：`build/grt/v28_accumulator.py`，helper在signed61会使LOD -1280→2303。
资源尚非完整分配额验收：setup4300/5400/32/2已按A待重定；raster3300/4300/0/0、
perspective5500/6000/12/1、texture7500/6200/76/1、texture_ram600/450/0/16仍为硬额。
仍需setup调度/其余算术、顶点cache/状态、寻址/cache/采样、PolygonOffset，
完整顶层/PERF/filelist、同DDR期望片元流包测；G2-10 miss率和setup/单双纹理片元率均未测。
顶点cache已批准每tile接收同拍清有效位；命中率/PERF14待测；点线表/diamond-exit尚未接入。

透视算术组合代理：6×N62、双lane倒数/U/V、quad LOD、14拍S/T延迟及25拍维度/行标记；
Yosys实际6242普通LUT/5429 FF/8 APM/1 DRM，加两份16×92 LUTRAM的92 LUT，共6334 LUT。
generic LUT6不映射进位链，与5500相差834（15.16%）；不能据代理值判定PDS超额。
复现`yosys -s build/grt/perspective_area.ys`，原始`perspective-area-yosys.log`，泛用ltp13。
协调者已批准保留4导数/规格吞吐继续集成；分配额仍5500，首次完整T功能提交后发PDS探针判定。
