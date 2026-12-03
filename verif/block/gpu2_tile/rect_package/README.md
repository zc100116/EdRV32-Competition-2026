# GPU2 矩形 T 包独立验证

依据 `gpu-v2-spec.md` v0.44 §2.11/§7、`gpu2-codex-rect-testplan.md`
RC06–RC08，以及 `2026-11-29-gpu-v2-unit-interfaces.md` §4.2/§4.3。
本目录仅观察冻结的 `edrv32_gpu2_tile` 顶层端口；没有读取被测 RTL 实现。
旧 `../package/` 保持不变，只导入其 `triangle_packets` 参考函数。

`rect_vectors.py` 直接按像素中心不等式和两个轴的整数仿射公式生成期望；
Z 用 `tile.fp_exact` / `pixel.nearest`，LOD 用 `persp.lod_span`，过滤用
`texture.sample`。DDR 与期望分别写入 `build/grt/rect_package/memory.hex` 和
`vectors.txt`，生成物不入库。只有两幅 8×8 RGBA8 纹理，不扩大格式/状态矩阵。

| 项目 | 定向场景 | 有效像素 |
|---|---|---:|
| RC06 | D16、D24 常量：奇数起点、尾部单 lane、精确/稍过半像素边界、负目标坐标、空矩形、Z 夹取、PRIMARY、雾、矩形不加 PolygonOffset | 各 30 |
| RC06 | 一个矩形跨四个 tile，scissor 与 70×66 目标共同裁剪 | 1 / 6 / 2 / 12 |
| RC06 | 单纹理 NEAREST，两个轴均有非零仿射导数、正负纹理坐标 | 48 |
| RC06 | 单纹理 LINEAR，单元 0 启用，按未 wrap 的 level 0 坐标越界丢弃 | 158 |
| RC06 | 双纹理：独立的双轴仿射，LINEAR / NEAREST | 35 |
| RC07 | 两个小混合列表：STATE、三角形、矩形、CLEAR、状态切换和尾块 END；两 tile 任务之间 host 改图后 TEX_INVALIDATE | 各 151 |
| RC08 | 先用 8×8 矩形暖满纹理，再测 NEAREST、LINEAR 的 64×64 全覆盖矩形 | 64 / 4096 / 4096 |

共 15 个顶层任务（含 1 个 INVALIDATE）、62 个有序组、8880 个有效像素。
END 是列表尾块带来的 `frag_kind=3`；INVALIDATE 使用冻结的 `tjob_kind=1`，
不是虚构的列表项。host 更新与 Python 模型对同一纹理的全部 256 B 异或
`0x00ff55aa`，确保后续三角形及矩形读到新纹素。

SV 按图元维护期望像素集合，检查每个有效 lane 的 x/y、Z、PRIMARY、tex0/tex1、
雾、coverage，以及重复/遗漏覆盖和 lane 奇偶约束。图元边界和 STATE/CLEAR/END
逐项保持列表顺序；图元内允许接口规定的光栅顺序和合法单槽拆分，不比较无效
lane 的未定义 payload。两个 DDR 读口采用旧 package 的单在途 burst BFM，
有 AR 背压和 R 延迟，R payload 保持到握手；常规输出施加固定种子的背压。

RC08 无输出背压，纹理全部 256 B 已暖满 cache；s/t 每像素步长为 1 纹素，
NEAREST 不冲突相邻 bank。每个测量任务必须输出 2048 个完整双槽对；对索引
128 与 1920 的握手周期相减，直接比较中间 1792 对的 1792 / 3584 拍。
分别打印从顶层任务握手到首个片元握手的延迟，启动/收尾不计稳态。

本机准备与检查（不运行仿真）：

```sh
. ~/.local/opt/edrv32/env.sh
python3 -m py_compile verif/block/gpu2_tile/rect_package/*.py
python3 verif/block/gpu2_tile/rect_package/check_vectors.py
verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_gpu2_tile \
    -F rtl/filelists/gpu2_tile.f
verilator --lint-only --timing -Wall -Wno-BLKSEQ -Wno-SYNCASYNCNET \
    -DSIM_MODE --top-module tb -F rtl/filelists/gpu2_tile.f \
    verif/block/gpu2_tile/rect_package/tb.sv
python3 tools/check/verilog_style.py verif/block/gpu2_tile/rect_package
git diff --check
```

bench lint 的两个例外仅针对测试平台的顺序记分板阻塞赋值，以及测试平台同步观察
RTL 的异步复位。RTL 单独使用完整 `-Wall`。仓库风格脚本只扫描 `.v/.vh`，
本目录 `.sv` 的文件头、声明、缩进、100 列和端口连接另外人工核对。
`check_vectors.py` 核对数量、唯一坐标、全部字段宽度，以及手算的 Z 半值舍入、
边界覆盖、NEAREST wrap、LINEAR 四 tap 平均、混合列表顺序和全覆盖集合。

集成后由协调者在 `ssh sim-vm` 的独立 `/tmp/gpu2-codex-rect-verif` checkout 运行：

```sh
. ~/.local/opt/edrv32/env.sh
python3 tools/regress.py full --path verif/block/gpu2_tile/rect_package -j 1
```

runner 只构建一个 bench、`-j 1`、只执行一次，不重试。回归日志在
`build/regress/full/block/gpu2_tile/rect_package/verilator/run.log`。

准备阶段验证：2026-12-03，基于 `8db2b7441`；Verilator 5.020。
fixture 生成及手算样点检查通过，Python 语法检查通过，RTL 和 bench lint 为
0 告警，格式检查通过。本轮没有构建仿真二进制或运行 RTL；RC06–RC08 的功能
和吞吐 PASS 等待矩形 shade/output 集成后统一取得，以上准备检查不代表 RTL 通过。
