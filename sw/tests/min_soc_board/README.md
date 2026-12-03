# 最小 SoC 统一测试程序

依据 `docs/spec/min-soc-spec.md` 第 7 节和
`docs/testplan/min-soc-testplan.md` v0.1。工作目录为仓库根目录。

一条命令构建六份上板镜像、六份仿真镜像和 BIOS v0.18 ROM：

```sh
. ~/.local/opt/edrv32/env.sh && python3 sw/tests/min_soc_board/build.py
```

构建使用已入库的 `expected.h`，不在构建时重新生成参考值。所有构建串行进行。

产物：

| 用途 | 路径 |
|---|---|
| 上板 SRAM，64 位 HEX、16384 行 | `build/fpga/min_soc/<配置>/ip_ram_sram128.dat` |
| ROM，64 位 HEX、2048 行 | `build/fpga/min_soc/ip_rom_boot.dat` |
| 上板 ELF、map、反汇编、字节后门 hex | `build/sw/min_soc_board/<配置>/` |
| 仿真 ELF、map、反汇编、字节后门 hex | `build/sw/min_soc_board_sim/<配置>/` |
| BIOS ELF、map、反汇编、字节后门 hex | `build/sw/min_soc_boot/` |

配置名为 `w1_none`、`w1_f`、`w1_fd`、`w2_none`、`w2_f`、`w2_fd`。
`.dat` 沿用 `tools/fpga/mem_init.py` 的小端 64 位打包和未用地址补零格式。
`rom.hex`、`sram.hex`、`ddr.hex` 沿用 `tools/elf2mem.py` 的区域相对字节地址格式；
本程序的转换使用 `min_soc_address_map.json`，包含完整的 128 KiB SRAM 区间。
仿真使用 `build/sw/min_soc_boot/rom.hex` 和相应仿真目录的 `sram.hex`。

`SOC=min` 在 `sw/Makefile` 中使用生成的 `min_soc_map.h` 和独立的
`build/sw/min_soc/soc_memory.ld`，不会覆盖其他 SoC 的链接内存表。
BIOS 源码没有修改。其 ETH 菜单项保留，按最小 SoC 规格在本 SoC 不可用；
正常启动不进入菜单，直接运行 SRAM 中的程序。

构建参数和行为：

- `MIN_WIDTH=1|2`、`MIN_FMT=0|1|2` 分别指定宽度和 NONE/F/FD，写入首行；
  后者与 `misa.F/D` 核对。不一致输出 `TEST 0 config FAIL` 后继续。
- ABI 按协调者确认后的规格 7.4：NONE=`ilp32`、F=`ilp32f`、FD=`ilp32d`。
  各镜像的全部源码和库使用同一个 ABI。
- 项目源码使用 C11、`-Wall -Wextra -Werror -O2` 和 BSP 的默认自由环境选项。
  CoreMark 另使用规格的六个调优选项：`-funroll-all-loops -finline-limit=600`
  `-falign-functions=8 -falign-jumps=8 -falign-loops=8 -mbranch-cost=1`。
  协调者已授权仅对未修改的上游 `core_list_join.c` 加
  `-Wno-maybe-uninitialized`；该诊断选项不进入官方编译选项输出。
- 上板 CoreMark 使用原始 `core_main.c`，`ITERATIONS=10000`，保留官方 CRC、
  10 s 判定和官方结果输出。统一程序根据官方验证结果输出 TEST/PERF 行。
- `MIN_SIM` 只把 DDR March C- 缩至 64 KiB、cache_stream 缩至 64 KiB，
  CoreMark 改为一次迭代并移除 10 s 判定。其余逻辑相同；仿真的 UART 模型应在
  `INPUT irq_plic: send one character within 5 s` 提示后发送一个字符。
- FP 性能项使用 FV17 的原始 `kernels.c` / `whetstone.c`、相同 WORKLOAD/SINGLE
  参数和浮点优化选项。每个负载在上板和仿真均运行一次；F 跑四个 S 负载，FD
  跑四个 S 和四个 D 负载。每个负载的私有可写段按 FV17 的 rotate/XOR 算法
  得到结果，与同一程序的 Spike 离线结果比对。没有修改原始负载源码。
- 依规格顺序运行适用测试：NONE 跑 1–11、13，F/FD 跑 1–10、12–14。
  UART 输出为 CR LF；每项一行 TEST，失败行给出期望值、实际值及检查名称。
  第 7 项无输入输出规定的 SKIP，不计入 pass/fail。
- 每完成一项翻转 GPIO bit4（LED0）；结束后无失败点亮 bit5（LED1），
  有失败点亮 bit6（LED2）。LED3/4 不使用；结果经 SYSCTRL `SIM_EXIT` 上报。
- SRAM 测试范围为 `__bss_end` 到 `__stack_bottom`；顶部预留 4096 字节栈，结束时打印栈的最高用量 stack_used。
  所有 cache 维护只通过 BSP 接口；FENCE.I 使用架构指令。

离线参考值：

```sh
. ~/.local/opt/edrv32/env.sh
ulimit -v 4000000
python3 sw/tests/min_soc_board/gen_expected.py
```

该脚本只生成 `expected.h`：用相同的 `ops.c`、`int_ops.def`、`fp_s.def`、
`fp_d.def` 输入和 FV17 负载分别构建 NONE/F/FD 参考程序，在 Spike 中执行后
读取 signature。临时 ELF、链接脚本和 signature 均在 `build/sw/min_soc_reference/`。
整数表按操作列表顺序，每条指令使用六组输入；FP 表按相应 `.def` 顺序存储
低字、高字、fflags。包括五种动态/静态舍入、异常标志及累计、次正规数、
单次舍入 FMA 反例和 NaN-boxing；FD 另检查两个 beat 的访存与未对齐陷阱。

复现参考表一致性检查（不计算哈希）：

```sh
cp sw/tests/min_soc_board/expected.h build/sw/min_soc_reference/expected.before.h
python3 sw/tests/min_soc_board/gen_expected.py
cmp build/sw/min_soc_reference/expected.before.h sw/tests/min_soc_board/expected.h
```

2026-12-02，开发检出基线 `0122b51c`，GCC 15.2.0、Spike 1.1.1-dev：
六份上板、六份仿真和 ROM 全部编译链接通过，最终构建日志无告警；
参考生成脚本复跑后 `cmp` 返回 0。日志分别为 `build/min_soc_build.log`、
`build/min_soc_reference_repeat.log`。按任务要求没有在本机运行 RTL 仿真。

上板镜像 SRAM 大小（字节）：

| 配置 | text | data | bss | 栈 | SRAM 总占用 | 剩余 |
|---|---:|---:|---:|---:|---:|---:|
| w1_none | 34656 | 12 | 2904 | 8192 | 45784 | 85288 |
| w1_f | 51152 | 336 | 19708 | 8192 | 79744 | 51328 |
| w1_fd | 67336 | 336 | 52132 | 8192 | 128376 | 2696 |
| w2_none | 34656 | 12 | 2904 | 8192 | 45784 | 85288 |
| w2_f | 51152 | 336 | 19708 | 8192 | 79744 | 51328 |
| w2_fd | 67336 | 336 | 52132 | 8192 | 128376 | 2696 |

`text/data/bss` 来自 `riscv-none-elf-size`；总占用按
`__bss_end - EDRV32_SRAM_BASE + 8192` 计算，包含初始化数据的保留副本和段间对齐，
因此不是前四列简单相加。链接器按 128 KiB SRAM 和预留栈检查大小。
仿真配置对应总占用为 NONE 45720、F 79680、FD 128248 字节，
剩余分别为 85352、51392、2824 字节，两种宽度相同。
ROM 实际占用 8948 字节，16 KiB 中剩余 7436 字节。
