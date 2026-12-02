# CPU v3 规模评估模型

这些模型只用来在写 RTL 前比较结构，不是参考模型，也不代替 RTL 性能测量。它们从 Spike 的退休指令流给每条指令算时间，
没有模拟 load 取消和重放、TLB、脏行写回和错误路径的 cache 影响。

```sh
git submodule update --init third_party/coremark
TRACES=<视觉和 LVGL 指令流目录> tools/cpu/eval/cpu3/run.sh <模型> <im|imc> <DDR 拍数>
```

结果写到 `build/cpu3_eval/<模型>_<im|imc>_<DDR>.txt`。`TRACES` 默认为 `build/v017/input`，目录下需要
`vision/`、`render/` 的 `coremark.elf` 和 `spike.log`（旧指令流，RV32IM，没有 C、Zba、Zbb）。
其余程序由脚本编译：CoreMark 10 次迭代，以及 `k.c` 中的哈希表、查找树、排序、LZ、解释器和大块拷贝。

| 模型 | 比较内容 |
|---|---|
| `size.cpp`（用 `im`） | 物理寄存器、ROB、发射队列、取指宽度、未命中数、ALU 数、延迟 |
| `fetch.cpp`（用 `im` 和 `imc`） | 有无 C 时每拍取 8 或 16 字节 |
| `lsq.cpp`（用 `imc`） | load/store 的执行顺序规则 |
| `predictor.cpp`（用 `imc`） | TAGE、BTB、间接跳转预测和 L1 |
| `queue.cpp`（用 `imc`） | 统一或分开的发射队列 |
| `bind.cpp`（用 `imc`） | 重命名时绑定 ALU、按写入者分组的寄存器、检查点数量 |
| `bind_free.cpp`（用 `imc`） | 按空闲寄存器数量选择 ALU，各组寄存器的等待拍数 |
| `load_pool.cpp`（用 `imc`） | load 寄存器组的大小 |
| `final.cpp`（用 `imc`） | 间接跳转表大小、每拍检查点数、store 地址等待 load 确认、MUL 延迟 |
| `iq.cpp`（用 `imc`） | 队列表项保留、队列分 bank、load 等待表、store 队列大小、store 数据按序读取 |
| `bpred.cpp`（用 `imc`） | BTB 组织、TAGE 下标、历史更新时间 |
| `alubank.cpp`（用 `imc`） | 整数队列 bank 与 ALU 绑定、访存队列 12 项（RTL 第一版之后补测） |
| `wide.cpp`（用 `imc`） | 取指宽度、误预测、load 延迟、访存口数，以及 3、4 条宽（RTL 第一版之后补测） |
| `study.cpp`（用 `imc`） | 资源与性能取舍：误预测 6/7 拍、load 2 拍、缩小各队列、3 条宽与 ALU/访存口组合（设计记录 2026-12-02-cpu3-perf-area-study） |
| `real.cpp`（用 `imc`） | 可实现的缩短做法：DP 直接发射、基址早就绪时的提前地址，以及与 3 宽 3 ALU 的组合 |
| `fw.cpp`、`bound.cpp`、`regs.cpp`（用 `imc`） | 三发射：取指 8/16 B、提交 2/3、ALU 绑定、整数队列 15/18、按 ALU 分 bank、寄存器组大小（设计记录 2026-12-02-cpu3-3wide） |

`fetch.cpp` 之后的模型用 PC 的第 1 位以上作为预测器下标，所以不带 C 的程序会浪费一位下标，
有无 C 的结果不能直接比较；同一种程序的不同配置可以比较。
设计记录第 1 至 5 节的 CoreMark 数字来自最早的实验编译，第 6 节的 `final` 由本脚本编译。两种编译的 CoreMark
周期约相差 0.3%；最早的编译多带一个 `-Werror`，可能因 `BUILD_CFLAGS` 字符串不同改变了代码和数据的位置，但没有单独验证，其余 8 个程序完全相同（`load_pool imc 40`）。
