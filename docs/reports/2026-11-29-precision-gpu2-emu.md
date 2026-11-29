# GPU v2 PC C 模拟器逐位比较（G-M04）

- 实现 commit：`37adfff8f228a11f616093890f0ced8fd2adf163`。
- 依据：gpu-v2-spec v0.25；期望来自只读 Python v2 commit `873678445`。
- 新增 `tools/gpu/emu2/`；旧 `tools/gpu/emu/` 和 Python 模型未修改。
- 本机 GCC 13.3.0；sim-vm GCC 11.5.0、Python 3.8.16；仅标准库及 `__int128`。
- 功能模型，无器件、时钟或性能测量；不与旧 v0.3 的运行速度作比较。
- 远端独立目录：`/tmp/gm04-emu2-task-713923802`；每次仅一个测试进程。
- 本机日志：`build/gpu-emu2/` 下的 `selftest.log`、`followup.log`、`final.log`、
  `commands.log`、`control.log`、`bin.log`、`sfu-final.log`、`limits.log`。
- 实测按函数分阶段执行；早期缺失的只读包依赖和测试适配器已修复，补跑受影响项。
  原始日志保留阶段中止信息；以下结果取各项最终 PASS，不将中止记为通过。

构建命令（仓库根目录）：

```sh
flock /tmp/edrv32-sim.lock timeout 60 bash -c \
  'ulimit -v 307200; make -j1 -f tools/gpu/emu2/Makefile'
```

远端分阶段实测使用 `python3 -B -u -c`，导入 `selftest as t` 后安装相应
`install_*` 比较桥并调用 `sg.main()`、`sb.main()`、`st.main()`、`sp.main()`、
`sx.fp32_tests/sfu_tests/vertex_tests/setup_tests/setup_precision_tests/raster_tests()`，
以及 `command_cases/directed_commands/pixel_commands/expected_failures/sfu_limits()`。
全部阶段可用下列完整入口重现（依赖复制范围和文件格式见 emu2/README.md）：

```sh
ssh sim-vm
cd /tmp/gm04-emu2-task-713923802
make -j1 -f tools/gpu/emu2/Makefile
python3 -B -u tools/gpu/emu2/selftest.py
```

| 场景或检查 | 数量与结果 |
|---|---|
| 原命令自检 | 3128 项通过，4 场景、2176 个独立期望像素；APB/IRQ 同步比较 |
| 原几何/bin | 473 项通过；C 的 44 次 draw、176 个尾块及 320077824 B DDR 零差异 |
| 原 tile 检查 | clear/load/store 769、三角形 53、双纹理 8、像素流水 48 项通过 |
| 原算术语料 | FP32 600000 操作、20000 DP、1350 定向；M5 顶点 3585 次比较通过 |
| SFU 最终重放 | 448380 请求逐位一致，含 EXP 子正规/零 43670；输出范围边界另 11 例 |
| source48/helper 桥 | final.log：16700 个源记录、86200 对 UV、11974 个 LOD 逐位一致 |
| 原像素/环境自检 | 全部原断言通过；final.log 中 C 环境桥 1104887 次 RGBA 零差异 |
| 新 CLI 场景 | 共 737：192 纹理、1 分段/队列、524 像素、15 ISA、4 极大比值、1 零地址 |
| CLI 字节结果 | 717 场景在 commands.log 中比较 27551076 B，全零差异；另 20 例见 final.log |
| 明确失败 | 点/线 G2-09 两例、DDR 越界一例均停止；ABORT、0xff、0x22 及第三列表忽略通过 |

纹理覆盖八内部格式、六 MIN×两 MAG 的缩小/放大、两个单元、全部 COMBINE 函数。
像素场景覆盖两颜色×两深度格式、72 个合法 BlendFunc、16 logic、八种比较和模板三路径。
CLI 比较目标 C/D/S、顶点/bin 原始字节，以及每次操作后的全部 69 个 APB 读值和 IRQ。
严格 C11 构建零告警；Python AST、100 列/Tab（Makefile 语法除外）和 git 空白检查通过。
Verilog 风格检查及 Verilator lint 不适用于本次纯 C/Python 工具。
未做：线和点覆盖（G2-09）、周期、cache、多线程、AXI 响应注错、可选 quad/后处理 AA。
