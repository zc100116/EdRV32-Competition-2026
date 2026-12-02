# CPU v2 IP 规格

| 项 | 内容 |
|---|---|
| 版本 | v1.1 |
| 日期 | 2026-12-02 |
| 状态 | 已冻结（用户 2026-12-02 批准冻结 W1/W2；修改前必须由用户确认）；此前已确认（用户 2026-11-28 决定接口冻结与配置收敛；v0.4 后端结构由用户授权协调者定稿；v0.5 TAGE训练结构、v0.6 RAS栈顶恢复、v0.7 单发射改为满配结构、v0.8 取消IB直通与管线独立前进由用户 2026-11-29 确认；v0.10 取消gshare、HPM改为4个由用户 2026-11-30 确认；v0.11 双发射F1方向和同组WAW、v0.12 JALR只进管线0由用户 2026-11-30 授权协调者决定；v0.13 由用户 2026-12-01 决定D$改进也用于单发射，其余由协调者按 2026-11-30 的授权决定；v0.14 双发射x0基址load不提前由协调者按同一授权决定；v0.15 固定实现Zbb由用户 2026-12-01 决定，目标未对齐的B/JAL不配对由协调者按同一授权决定；v0.19 同址读写规则由用户 2026-12-02 确认；v0.20 提前基址预选由用户 2026-12-02 选择；v0.21 D$ LRU更新条件由协调者按 2026-12-01 小修改的授权补充；v1.0 按卡144和仿真实测填写C10，整片频率交由SoC规格，由用户 2026-12-02 确认）；无待定事项 |
| 范围 | 独立可移植 CPU v2 IP：整数核、L1 I$/D$ 及控制器、可选 FPU 集成 |
| 关联文档 | docs/spec/fpu-spec.md、docs/testplan/cpu-v2-testplan.md、docs/testplan/fpu-testplan.md、docs/plan/cpu-v2-plan.md；docs/design/2026-11-27-cpu-v2-architecture.md 第四轮；docs/design/2026-11-27-cpu-v2-fpu.md 第二版；docs/spec/edrv32-soc-spec.md |

## 1. 概述

1.1 CPU v2 必须是可移植的独立 IP；在 EdRV32 SoC 中必须工作于 clk_sys，作为控制和通用计算核心，通过两个 AXI64 主口访问系统总线。

1.2 本规格定义新 IP。`docs/spec/cpu-spec.md` v0.23 和 `docs/spec/cache-spec.md` v0.14 继续描述正在使用的旧核，不因本草稿改变。本文明确引用的旧规格仅作为兼容契约，不继承其旧流水实现和时序数字。

1.3 FPU 内部算术和流水必须符合 `fpu-spec.md`；CPU 集成必须符合本文第3节、4.2、5.6。

## 2. 功能描述

### 2.1 ISA 与配置

必须实现 RV32IM、Zicsr、Zicntr、Zifencei 和 M 态；不实现 C、A、PMP、S/U、调试模式、触发器和 NMI。指令必须 4 字节对齐，整数 load/store 必须自然对齐。必须实现 Zba，仅包含 RV32 的 SH1ADD/SH2ADD/SH3ADD。必须实现 RV32 的全部 18 条 Zbb 指令：ANDN/ORN/XNOR、CLZ/CTZ/CPOP、MIN/MINU/MAX/MAXU、SEXT.B/SEXT.H/ZEXT.H、ROL/ROR/RORI、ORC.B/REV8；其他Zb*编码必须按非法指令处理。

FPU_FORMAT 必须为 NONE、F 或 FD；F/FD 的完整软件可见行为见 fpu-spec 2、4、6。NONE 必须不实现 FP 状态和 FP CSR，F 必须不接受 D 指令。

### 2.2 构建参数与固定结构

CPU 必须只提供以下两个构建参数；其他结构必须按固定表实现，不保留独立开关。

| 参数 | 合法值 | 板级取值 |
|---|---|---|
| ISSUE_WIDTH | 1（单发射）、2（双发射） | 2 |
| FPU_FORMAT | NONE、F、FD | F |

| 固定结构 | 单发射 | 双发射 |
|---|---|---|
| 快速预测 / TAGE | BTB命中即预测跳转（无gshare）；TAGE 2×512，历史12/96 | 条件分支的快速预测用TAGE基表方向（5.4），其余同左 |
| BTB / RAS | 128项（字索引奇偶bank） / 8深 | 同左 |
| IB | 8组FIFO，另有头寄存器和组内下一条 | 8组FIFO，另有2个头寄存器和1个待入头的字 |
| 取指 | 64位、8B对齐组 | 同左 |
| 整数RF | 异步2R1W，2048数据bit | 异步4R2W，2个写bank×4个读副本，8192数据bit，32位bank表 |
| MUL / JALR | 单管线共用入口 | MUL一个，两条管线都能进入；JALR只在管线0 |
| DIV | radix-4位长提前结束，独立符号修正拍 | 同左 |
| HPM | 4个（3–6），事件4/9/11/12/13/14/16 | 同左 |
| Zba / Zbb | SH1ADD/SH2ADD/SH3ADD、全部18条Zbb，固定实现 | 同左；单拍Zbb两条管线都支持，其余只在管线0（5.2） |
| LSU / 缓存 | 单LSU，I$/D$各32KiB/2路/32B行，不合并双load | 同左 |

| FPU格式固定结构 | NONE | F | FD |
|---|---|---|---|
| FP RF | 无 | 32×32，3读1写 | 32×64，3读1写 |
| 运算、等待和写回 | 不实例化 | 5.6 | 5.6，数据宽度64位 |

两种配置的FPU相同。流水按程序顺序提交，不设完成队列、tag和年龄比较。

合法配置必须为2×3共6种，全部完整回归；本SoC板级必须为双发射+F。

### 2.3 发射与执行能力

必须顺序发射和按序提交。程序槽0较老、槽1年轻，同组两条一起前进；执行管线与程序槽分离，退休、异常、中断、冲刷和WAW必须按槽年龄判定。

| 执行管线 | 单发射 | 双发射 |
|---|---|---|
| 管线0 | 全部类型 | 全部类型 |
| 管线1 | 无 | A整数ALU（含移位/Zba/单拍Zbb）、B条件分支/JAL、M乘法 |

J为JALR，Z为M级完成的Zbb（5.2），L为整数LSU，D为DIV，P为FP算术/转换/比较/搬移/FP访存，S为CSR/系统/FENCE；这些类型必须进入管线0。单发射必须每拍至多发射一条。双发射两条同组必须满足：

1. 必须存在一条进入管线1、另一条进入管线0的分配。槽1可由管线1执行时，槽0→管线0、槽1→管线1；否则槽0可由管线1执行时必须互换。因此年轻LSU/DIV/Z可与老A配对。目标地址第1位为1的B/JAL（取指目标未对齐）必须不配对，并在管线0单独执行；管线1因此不会产生异常。
2. 每组必须至多一条控制转移（B/J）、一条LSU、一条MUL、一条DIV、一条P；共享单元不复制。
3. S必须两个方向均不配对，在W级按程序顺序生效；FENCE、FENCE.I的等待见5.5。P进入管线0，可与任何能由管线1执行的无相关指令（A、B、M）同组，但FLD/FSD只能作为同组中较老的一条。
4. 槽1源等于槽0目的时必须禁止RAW配对（整数x0除外）；P的整数源和目的同样检查，FP寄存器编号不参与检查。同组WAW必须不配对，同一级因此不会有两条指令写同一整数寄存器；WAR必须不阻塞。
5. 槽1异常时槽0必须可正常提交，与管线分配无关。

## 3. 接口

### 3.1 模块和端口约定

所有端口必须同属clk_sys；每个模块必须有1位clk_i、rst_n_i（纯组合模块除外），控制寄存器异步复位，复位在本域同步释放，数据寄存器和阵列不复位。外部AXI64/APB必须沿SoC 4.1/4.3和旧cache-spec 2.3/4/5.3/5.4/6，PMA与寄存器不变；APB地址为12位。IP的端口见3.9。模块之间的端口由RTL定义，本规格只规定行为。

下表文件均以 `.v` 结尾，CPU根为 `rtl/cpu2/`，FPU根为 `rtl/cpu2/fpu/`，包装位于 `rtl/tech/`。

| 模块 | 职责和规格条款 |
|---|---|
| edrv32_cpu2_top | 外部AXI/APB/IRQ、模块连线；3、4.3 |
| edrv32_cpu2_frontend / edrv32_cpu2_tage | 取指PC、重定向、BTB/RAS、TAGE查询和训练；5.1、5.4、5.5 |
| edrv32_cpu2_icache / edrv32_cpu2_dcache / edrv32_cpu2_cache_ctrl | L1、写回、维护和APB；4.3、5.5、6.4 |
| edrv32_cpu2_ib / edrv32_cpu2_ib2 | 单/双发射IB，双发射另含预译码、配对和管线分配；2.3、5.5 |
| edrv32_cpu2_backend / edrv32_cpu2_backend2 | 单/双发射ID至WB，包括冲突、前递、RF和提交；2.3、5.1–5.3、5.6、6 |
| edrv32_cpu2_alu / edrv32_cpu2_shift / edrv32_cpu2_zbb | 整数ALU、移位、Zba和Zbb；5.2 |
| edrv32_cpu2_mul / edrv32_cpu2_div | 单MUL/单DIV；5.4 |
| edrv32_cpu2_csr / edrv32_cpu2_csr_check | CSR读写和合法性检查；4、6 |
| edrv32_cpu2_fpu 及其子模块（只在F/FD实例化） | FP RF、运算、写回；5.6，fpu-spec |

3.2–3.8：不再使用。v0.15以前的内部接口随完成队列结构一起删除。

### 3.9 L1外部逐信号表

I$模块AR/R前缀 `axi_`，在top改为 `ic_axi_`；D$五通道在top为 `dc_axi_`。下表 `x=ic/dc` 的AR/R各展开一次，AW/W/B仅dc；ID固定0。

| 顶层信号（完整后缀） | 方向 | 位宽 | 语义/握手 |
|---|---|---:|---|
| x_axi_arid_o | out | 4 | 固定0 |
| x_axi_araddr_o | out | 32 | 行对齐或原设备地址；ROM取指8B对齐 |
| x_axi_arlen_o | out | 8 | 行3、单拍0 |
| x_axi_arsize_o | out | 3 | 行/ROM3，其他0..2 |
| x_axi_arburst_o | out | 2 | INCR=01 |
| x_axi_arvalid_o / x_axi_arready_i | out/in | 各1 | AXI保持到握手 |
| x_axi_rid_i | in | 4 | 返回ID0，既有协议，不加检查端口 |
| x_axi_rdata_i | in | 64 | 读数据 |
| x_axi_rresp_i | in | 2 | OKAY/SLVERR/DECERR沿既有错误路径 |
| x_axi_rlast_i | in | 1 | 最后beat |
| x_axi_rvalid_i / x_axi_rready_o | in/out | 各1 | 接收缓冲容量反压；错误仍收完突发 |
| dc_axi_awid_o | out | 4 | 固定0 |
| dc_axi_awaddr_o | out | 32 | 写回行/设备原地址 |
| dc_axi_awlen_o | out | 8 | 行3、单拍0 |
| dc_axi_awsize_o | out | 3 | 行3、设备0..2 |
| dc_axi_awburst_o | out | 2 | INCR=01 |
| dc_axi_awvalid_o / dc_axi_awready_i | out/in | 各1 | 保持到握手 |
| dc_axi_wdata_o | out | 64 | 对应64位数据lane |
| dc_axi_wstrb_o | out | 8 | 按原addr[2:0]移位掩码 |
| dc_axi_wlast_o | out | 1 | 最后beat |
| dc_axi_wvalid_o / dc_axi_wready_i | out/in | 各1 | 与AW独立握手，保持负载 |
| dc_axi_bid_i | in | 4 | 返回ID0 |
| dc_axi_bresp_i | in | 2 | 写回错误走APB，设备错误走指令访问异常 |
| dc_axi_bvalid_i / dc_axi_bready_o | in/out | 各1 | B完成写事务 |
| apb_paddr_i | in | 12 | 系统槽5内偏移，沿SoC4.3 |
| apb_psel_i / apb_penable_i / apb_pwrite_i | in | 各1 | APB setup/access/方向 |
| apb_pwdata_i / apb_pstrb_i | in | 32/4 | 既有寄存器写数据/字节选通语义 |
| apb_pready_o / apb_prdata_o / apb_pslverr_o | out | 1/32/1 | APB完成/读值/错误；未列偏移读0写无效，不新造错误 |

外部另有 `clk_i/rst_n_i`、`irq_meip_i/irq_msip_i/irq_mtip_i`、`mtime_i`、`cache_irq_o`、`debug_o[63:0]`，中断和时钟、复位各1位，mtime_i为64位，debug_o见4.1。APB超时只由现有桥实现，cache不新增计时器。所有AXI事务发出后不能取消。

### 3.10 技术包装逐信号与几何

除表中注明的项以外，端口必须为 `clk_i`、`wr_en_i`、`wr_addr_i`、`wr_data_i`、`rd_addr_i`、`rd_data_o`，数据RAM和脏位RAM另有 `wr_mask_i`，同步RAM按包装定义的读使能。异步RAM当拍读出，同步RAM下一拍读出，不带valid/ready。包装不处理冲刷。同步RAM在同一时钟沿对同一地址既写又读时，读出值未定义（Logos2 DRM用户指南UG040002 V1.2 4.5），RTL不得让这次读出值影响任何结果，也不得依赖它是旧值或新值。

| 包装名称（rtl/tech，省略.v） | 读方式 | 深度×位宽 | 实例数 |
|---|---|---|---|
| edrv32_ram_cpu2_rf | 异步 | 32×32 | 整数：单发射2，双发射8；FP RF：F 3，FD 6 |
| edrv32_ram_cpu2_btb | 异步 | 64×59（有效位、标记、类型、call和目标，高位保留） | 2（奇偶bank） |
| edrv32_ram_cpu2_base / _base_train | 同步 | 2048×2 / 4096×2 | 2 / 1 |
| edrv32_ram_cpu2_tage / _tage_train | 同步 | 256×16 / 512×16 | 4 / 2 |
| edrv32_ram_cpu2_cache_data64 | 同步 | 2048×64，8位字节写使能 | I$、D$各2路，共4 |
| edrv32_ram_cpu2_cache_tag | 同步 | 512×19（valid+tag） | I$、D$每路1；双发射D$另有store查询副本2；单发射共4，双发射共6 |
| edrv32_ram_cpu2_cache_dirty | 同步 | 512×2，每路1位脏位，按路写掩码 | 1（D$） |
| edrv32_ram_cpu2_cache_lru | 同步 | 512×1 | I$、D$各1，共2 |

### 3.11 退休trace（顶层内部线）

单发射j=0，双发射j=0,1按年龄排列；只有一条时，它必须在0。各字段只在对应valid有效的拍有意义。名称均以 `_w` 结尾。

| 信号 | 位宽（单发射；双发射） | 语义 |
|---|---:|---|
| trace_valid_w / trace_pc_w / trace_instr_w | 1/32/32；2/64/64 | 每条退休的valid、PC和编码 |
| trace_rd_w / trace_rd_data_w / trace_rd_late_w | 5/64/1；10/128/2 | 整数目的寄存器（无写为0）和值；late为1表示值由trace_late给出 |
| trace_late_valid_w / trace_late_rd_w / trace_late_data_w | 1/5/32 | DIV和FCVT.W在退休之后写回的整数值，按程序顺序给出 |
| trace_mem_valid_w / trace_mem_store_w / trace_mem_addr_w / trace_mem_data_w / trace_mem_mask_w | 1/1/32/64/8；2/2/64/128/16 | 每条访存的架构记录 |
| trace_csr_valid_w / trace_csr_addr_w / trace_csr_data_w | 1/12/32；2/24/64 | 每条实际CSR写的地址和最终写入值 |
| trace_trap_w / trace_cause_w / trace_trap_pc_w / trace_tval_w | 1/32/32/32 | 陷阱；故障项不置退休valid |
| trace_fp_valid_w / trace_fp_rd_w / trace_fp_data_w | 1/5/64 | 只在F/FD；FP RF写回，F只用低32位；每拍至多一次，按写回顺序给出，同一寄存器的各次写回保持程序顺序 |

可缓存store从提交起对架构生效，不要求已经写入阵列或总线。

## 4. 寄存器

### 4.1 整数 CSR

必须继承旧 cpu-spec v0.23 第5节 CSR 的地址、访问规则、复位和 WARL 语义；下表列出完整地址组。CSR 使用地址编号，无 MMIO 偏移。

| 地址 | 名称 | 访问/复位/位域 |
|---|---|---|
| 300 | mstatus | RW；MPP=3，其余0；MIE/MPIE，FP时新增FS/SD见4.2 |
| 301 | misa | WARL只读实际配置，写忽略；MXL=RV32，I/M及启用F/D |
| 304 / 344 | mie / mip | RW / RO，0；MEIE/MTIE/MSIE及MEIP/MTIP/MSIP |
| 305 | mtvec | RW，0；BASE/MODE，MODE=2/3写为0 |
| 320 | mcountinhibit | RW，0；CY、IR、HPM3–6，其余0 |
| 323–326 | mhpmevent3–6 | RW，0，低5位事件编码 |
| 340 / 341 / 342 / 343 | mscratch/mepc/mcause/mtval | RW，0；mepc低2位0，mtval规则见6.1 |
| B00/B80、B02/B82 | mcycle/h、minstret/h | RW，0，64位低/高32；minstret每拍加0..ISSUE_WIDTH |
| B03–B06/B83–B86 | mhpmcounter3–6/h | RW，0，4个64位计数器 |
| C00/C80、C01/C81、C02/C82 | cycle/h、time/h、instret/h | RO别名；time来自mtime_i |
| C03–C06/C83–C86 | hpmcounter3–6/h | HPM的RO别名 |
| F11–F14 | mvendorid/marchid/mimpid/mhartid | RO，0 |

两种配置都必须实现HPM3–6，每个计数器由各自的mhpmevent选择事件。不存在CSR或写RO CSR必须非法指令，misa写忽略例外。计数器软件写与自动增加同拍必须软件写优先。事件延迟一拍计数。

事件编码沿旧 cpu-spec 7.1，只实现以下7种，其余编码（1–3、5–8、10、15及17–31）写入后保存但不计数：4退休的控制转移条数；9 D级因源数据未就绪而等待（load、MUL或CSR结果；DIV造成的等待不计）；11不可撤销设备事务等待；12可发射但IB空；13/14每次I/D miss分配；16寄存的分支/跳转误预测恢复。

`debug_o` 必须沿旧核7.2位图；[4:2]改为 `min(IB驻留数,7)`，[12:11]改为两条退休valid，[13]ID局部等待，[14]提交头访存等待，[16]EX/MEM解析的寄存重定向，[17]F2纠正，其余同义字段保持，保留[31:30]=0。该截断只用于观察。


### 4.2 相对旧核的软件可见差异

| 差异 | v2 规定 |
|---|---|
| Zba | 固定支持三个RV32 shift-add |
| Zbb | 固定支持全部18条RV32 Zbb指令 |
| F/D | 按配置增加misa位、FP寄存器和001/002/003 CSR，见fpu-spec |
| mstatus | 含FP时增加FS[14:13]及SD[31]；复位FS=Off，Dirty/SD必须沿fpu-spec 4 |
| HPM | 固定4个（3–6），带cycle/instret/time |
| 精确异常/中断实现位置 | 从旧M级改为W级提交；异常码、优先年龄、mepc/mtval和M态入/返陷阱语义必须一致 |

### 4.3 cache APB 寄存器

必须沿用 cache-spec v0.14 第4节，无新增寄存器。

| 偏移 | 名称 | 访问 | 复位 | 位域/行为 |
|---|---|---|---|---|
| 000 | ID | RO | 00050001 | 类型5、版本1 |
| 008 | STATUS | RO | 0 | bit0 BUSY |
| 00C | IRQ_EN | RW | 0 | bit1写回错误使能 |
| 010 | IRQ_STAT | RW1C | 0 | bit1错误，新错误优先于同拍清除 |
| 014 | ERR_ADDR | RO | 0 | 最近写回错误行地址 |
| 020 / 024 | OP_ADDR / OP_SIZE | RW | 0 | 范围起始地址/字节数 |
| 028 | OP_CMD | WO | — | 1 clean、2 invalidate、3 clean+invalidate、4全D$ clean；其他值/BUSY写无效 |

未列偏移必须读0、写无效。

## 5. 行为与时序

### 5.1 流水与提交

逻辑流水必须为IF/ID/EX/MEM/W/WB，按程序顺序前进；IF必须包含同步RAM取指的F1请求/F2响应物理边界。

| 级 | 必须完成的工作 |
|---|---|
| IF | PC、BTB/快速方向、同步I$、IB写入、TAGE F2 |
| ID | 译码、RF读、数据和DIV冲突判断、配对、合格load提前地址；判断FP冲突，结果只寄存 |
| EX | 前递、ALU、地址、分支和跳转解析、MUL/DIV入口、CSR合法性检查；FP RF读和FP合法性检查 |
| MEM | load返回、M级Zbb；FP运算第一段，FP比较、分类和FMV.X.W |
| W | 唯一提交点：陷阱、中断和CSR写生效，可缓存store进入store队列，设备访问，FP运算进入第二段 |
| WB | 写整数RF，写FLW/FLD的FP RF；DIV和FCVT.W在整数写口空闲时写 |

ID必须只读取IB头寄存器，本拍写入IB的指令最早下一拍进入ID，不得直通。最老指令不能发射时，年轻指令也必须等待。各级以组为单位前进；较老指令等待时，同组较年轻的一条一起等待。W级的最老指令有异常时，必须陷入并取消全部更年轻的指令；同组年轻指令有异常时，较老的一条必须先退休，下一拍再陷入。已经提交的DIV和FP运算不受取消影响；D$ miss和设备访问在W级等待完成。

DIV和FCVT.W必须占用自己的目的寄存器，直到写回；在此期间，读写该寄存器的指令必须等待。FP寄存器的占用见5.6。除这些冲突和FP CSR外，长操作不得停止后续指令。

每拍最多提交ISSUE_WIDTH条。可缓存store在提交时对架构生效。

### 5.2 RF、提前地址与延迟

双发射整数RF必须为2个写bank×4个32×32读副本，每条管线写一个bank；32位bank表记录每个寄存器最新的值在哪个bank，ID用它选择读出的副本，x0恒为0。同一拍不得有两条指令写同一寄存器（2.3）。单发射必须为2个读副本，没有bank表。两种配置都必须前递尚未写入RF的结果，不得依赖RAM同址读写的结果。

RAM/APM必须通过rtl/tech包装；ASIC必须以等价复制1R1W宏或原生4R2W寄存器堆宏替代，保持读延迟、年轻写优先及WB转发语义。宏名称/几何必须符合3.10。ASIC适配目标必须为edrv32_cpu2_asic_rf、edrv32_cpu2_asic_cache_data、edrv32_cpu2_asic_cache_tag；实际工艺cell在移植时绑定。

ID提前地址必须仅使用RF或已完成WB值。若EX、MEM中尚未完成的生产者写rs1，或WB乘法结果尚未完成，必须不合格；x0不构成依赖，但双发射中以x0为基址的load不合格，必须按普通访问完成。合格load在ID末给地址，EX返回先本地捕获再供消费者；不增加第二D$副本。store必须不提前。提前地址的立即数必须直接取I型字段，不经过立即数格式选择。双发射中，管线0的rs1读地址和提前基址的旁路选择必须在前一拍按IB下一拍的头部算出并寄存；选择按各级都前进（EX进MEM、MEM进W、W进WB）和本拍WB写入后的bank表计算，不含延迟写口；ID中实际的旁路选择与寄存的选择不同时，该load不合格。miss/设备/维护冲突必须按普通事务完成，未完成结果不得被消费者使用，提前查询必须与实际发射同沿，未随指令发射的查询必须丢弃。提前失败的load必须走普通访问，依赖它的指令在EX等待，不得重复执行load；hit不得组合反馈ID。

提前load与访存流水结果（两种配置）：① 提前load在EX的结果失效，或地址低位[7:3]与上一沿写入阵列的store相同（可能在同一64位行）时，必须在EX重读阵列，按普通load在MEM完成；选择只能用已寄存的地址位，命中判定仍须比较完整字地址。② 提前load在EX发现同字的较老store，或与上一沿写入阵列的store在同一64位行时，结果必须失效，不得在停顿后再作为命中；MEM级load与上一沿写入阵列的store在同一64位行时，阵列结果同样无效，必须按冲突完成。③ WB慢路径占用读口后，若以阵列命中结束，必须在结果返回的同一拍重读MEM级访问的地址，使其结果重新有效；这一拍不得增加延迟。④ 双发射的store必须用每路一份的tag副本查询，不占共享读口；tag副本与主tag必须同沿写入。单发射store使用共享读口。

| 结果 | 消费者最早进入EX的间隔（生产者进入EX为0） |
|---|---|
| ALU、链接地址 | 1 |
| 合格且实际命中的短load | 1 |
| 普通load | 2 |
| MUL低32位（指令MUL） | 单发射4，双发射3，全流水II=1；双发射在W级供D级捕获，不得用于提前地址 |
| MULH/MULHSU/MULHU | 4，全流水II=1 |
| 单拍Zbb：ANDN/ORN/XNOR、SEXT.B/SEXT.H/ZEXT.H、ROL/ROR/RORI | 1，与ALU相同 |
| M级完成的Zbb：MIN/MINU/MAX/MAXU、CLZ/CTZ/CPOP、ORC.B/REV8 | 3，全流水II=1；结果在W级供D级捕获，可用于提前地址 |
| CSR读 | 4；在W级读出，WB级起可用 |
| FP比较、分类、FMV.X.W（写整数寄存器） | 3，与M级Zbb相同 |
| DIV | 可变，从结果写入RF后起可用；日程见5.4 |
| FCVT.W[U] | 可变，从结果写入RF后起可用，规则与DIV相同（5.6） |
| 写FP寄存器的指令 | 见5.6 |

### 5.3 整数执行级

两种配置都必须只在EX执行整数ALU和分支，不实现晚执行。同组相关必须按2.3禁止配对。

### 5.4 乘除法与预测器

MUL/MULH/MULHSU/MULHU必须用33×33有符号乘法覆盖，APM输出必须直接进入本地结果寄存器，延迟4；双发射的MUL延迟3，低32位的高16位必须由已寄存的低积高16位与两个交叉积的低16位相加得到。DIV/DIVU/REM/REMU必须实现符号修正和ISA的除零/最小负数除-1语义。必须使用radix-4位长提前结束；k=max(0,bitlen(|a|)-bitlen(|b|)+1)，n=ceil(k/2)。接受沿E0；E1幅值/位数差，E2对齐/初始化；E3起每拍一轮，E(3+n)必须独立符号修正并捕获完成。正常L=3+n、无完成反压时II=L；k=0仍经过E3。除零/有符号溢出必须E1分类、E2交付，L=2。完成反压必须只延后交付、不重复计算。k=32时L=19。第7节旧第四轮周期仅是原模型基线，I03必须回放独立修正拍。

快速预测必须只用BTB和TAGE基表，不得增加存储：F1中BTB命中的字，单发射一律预测跳转；双发射的条件分支按基表方向位（F0读出、F1可用，含既有写旁路）预测，其他类型预测跳转。条件分支由F2的TAGE纠正方向；不设gshare和GHR；BTB必须保存目标、类型、有效和位置，RAS必须支持call/return、满覆盖最老、快照恢复；恢复时必须先写回快照的指针和计数，计数不为0时把快照栈顶写到指针−1，再按本条指令先pop后push；其他项不恢复，只影响预测。分支重定向到组内第二条时，不得重放第一条的RAS动作；F2纠正仍必须重新应用保留的前缀动作。BTB128/RAS8；基本更新/复位沿旧核。BTB有效位必须与表项存放在同一RAM中，复位后在I$初始化期间清零，此时不得取指。以下TAGE条款两种配置相同。

TAGE必须在F1的BTB快速预测外增加同步RAM基表4096×2和2张512×16标签表；F2选择最长匹配provider、次长alternate，无匹配用基表，方向不同必须纠正一拍。两表历史长度固定为(12,96)；每项tag10、计数3、usefulness2、valid1，共16bit。索引/标签必须采用分段XOR折叠，长历史必须注册折叠。

只有有F1查询token的存活条件分支必须训练TAGE和推进其过滤历史，BTB冷miss不得训练该状态。每表及基表必须有独立1R1W训练副本，不得在D级预读。每拍至多解析一条分支，训练事件也至多一条，不设待处理项。第t拍解析的事件在t末寄存；t+1读训练副本，t+2捕获各表当前行，t+3计算并写训练副本和预测副本，从t+3的F1查询起可见。行捕获必须旁路同址的当拍更新结果和上一拍已寄存的写入。F1查询必须与当拍更新事件的index/tag并行比较并注册，F2末级合并：分配或provider命中时覆盖方向，只减usefulness的写入不覆盖；base表按同址覆盖。BTB每拍至多写一项。误预测最多向更长表分配一项，分配压力下降低候选usefulness；具体编码/折叠和分配顺序必须如下。

令w=9、E=512，fold_w为所有w位分段XOR，h为该表截取历史；index=((pc>>2)^fold_w(h))&(E-1)，tag=((pc>>(w+2))^fold_10(h)^fold_9(h>>1))&1023，base=(pc>>2)&4095。

行编码 `{valid,tag[9:0],counter[2:0],usefulness[1:0]}`；初始invalid/counter0/u0，base/fast为01；软复位清历史/查询valid，方向RAM不并行复位，沿旧核上电初始化规则。最长匹配provider，次长alternate，无匹配用base；counter≥4预测taken，base≥2预测taken。provider为0表示base，1、2表示短、长历史表。

训练用上文捕获并旁路后的当前行；base饱和2bit更新，provider当前tag仍匹配才饱和3bit更新；仅预测与alternate不同才按预测正确与否增/减u。误预测按provider之后短到长查找，第一个invalid或u0项分配，counter=taken?4:3、u0；此前遇到的忙项u减1，最多分配一项。过滤历史只推进存活且有F1 token的条件分支，fast按全部解析条件分支。

### 5.5 取指与 L1

两种配置都必须使用64位、8B对齐的取指组，低字属于偶bank，高字属于奇bank；同组两个字必定在同一行。跳到组内高字时，必须丢弃低字。BTB为字索引、奇偶分bank，总容量128项；两字分别查询方向和目标，选择最老的taken。F2纠正必须恢复快照，再按最老的taken重新更新RAS。

IB必须使用固定头寄存器和8组FIFO。发出取指请求只能依据寄存的FIFO组数，并为F1、F2中的组预留位置，不得依赖本拍发射。

I$/D$必须各32KiB、2路、32B行、512组；tag=addr[31:14]。必须采用RAM元数据（valid/dirty/LRU/tag），本地hit/miss，写回/写分配D$，每侧至多一个miss；两种配置必须不实现双load合并。复位释放后第1至512个上升沿必须两路并行清各组valid和LRU，I/D并扫，随后才接受阵列请求；数据和D$脏位不复位，填充时必须清该路脏位。D$脏位必须与tag分开存放：store写入阵列时只写数据和脏位，不写tag；tag只在初始化、填充和维护失效时写入。D$ LRU只能按服务于访问的命中查询更新：提前load在EX第一拍的查询、MEM级访问自身的查询（EX读或S_REPLAY）、W请求的查询，以及双发射store的tag副本查询；其他字的阵列读出不得更新LRU。I$查询与同组tag写入同沿时，必须按未命中处理。I$整失效必须同样扫描512组，末组清除后给done；重叠填充必须收完但不置有效。

I$填充必须在写入第一拍数据之前使被替换行失效；填充完成前，该行不得命中。

D$脏替换行必须先读入行缓冲，随后写回与新行填充可以同时进行。下一次缺失的替换、维护开始和设备访问都必须等这次写回的B响应；维护写回必须收到B响应后才能把该行标为已清理或失效。设备store占用AW时，地址、长度和大小必须全部取自该设备访问。

D$必须有4项store队列，每项包括地址、32位数据、4位掩码和路；store提交时入队，按顺序写入阵列。load必须按字节合并同字较老store。PMA、AXI错误、非缓存和设备访问必须沿旧cache-spec 2.3、5.3、6，设备只在提交后发事务并等响应。

维护必须沿旧cache-spec 5.4：范围clean/invalidate/clean+invalidate、全clean；开始前排空store队列；invalidate必须允许丢弃脏数据；OP_SIZE=0仅命令1–3立即完成；范围每组至多访问一次；设备访问/状态轮询继续，可缓存请求延迟至维护结束。FENCE必须等store队列空；FENCE.I必须D$全clean→I$失效→从下一条重取。与在途填充重叠时失效优先，取消请求的填充可完成但不得回送已取消结果。组段必须固定16组，共32个脏标志；范围扫描次数必须为min(ceil((addr+size)/32)-floor(addr/32),512)，两路并查。外部软件必须以done/BUSY判完成；实际写回附加拍数仍待仿真测量。

### 5.6 FPU 集成与精确边界

**发射和检查。** P必须进入管线0，双发射的配对见2.3。ID判断FP冲突时，结果只能写入1位等待寄存器，不得参与ID的发射条件。等待寄存器为1时，P或5.6所述的CSR指令必须停在EX，直到冲突消失；同组另一条一起等待。以下情况必须等待：
1. FP源寄存器还没写回，或FP目的寄存器还没写回（RAW、WAW）；
2. 所需的DIV/SQRT或FCVT.W[U]仍被占用；
3. 更早的CSR指令还没提交；
4. 访问fflags、frm、fcsr或mstatus的CSR指令，在更早的FP指令全部写回且flags已计入之前。

EX必须检查FS=Off、未实现的编码和非法舍入方式，按非法指令报告（6.1）；动态舍入使用当时的frm，并随指令保存。检查通过以后，FP运算本身不得再产生异常。

**执行。** 操作数必须在EX末寄存，MEM计算第一段。FP比较、分类和FMV.X.W必须在MEM完成，使用整数写口，与M级Zbb相同。FMIN/FMAX、FSGNJ*和FMV.W.X也在MEM完成，与FLW一样在WB写FP RF。其他运算必须在W级提交后才进入第二段；此后固定延迟、不可停顿也不可取消（DIV/SQRT使用独立的迭代结构）。未提交的FP运算随冲刷取消，不得改变FP寄存器、fflags或FS。

**FP RF和写回。** FP RF每拍至多写一次。固定延迟的运算和FLW/FLD必须在W级确认写口和共用尾端（fpu-spec 5.2）可用，冲突时在W级等待，不得使用运算结果缓冲；等待期间仍可响应中断（FLW/FLD已开始的总线访问按6.2）。DIV/SQRT的结果必须保留在自身寄存器中，等没有其他运算进入共用尾端时再进入（fpu-spec 5.4）。未写回的FP目的寄存器在提交时登记，写回时清除；EX至W中还没提交的写者按寄存器号比较。写回值必须能在同一拍旁路到EX的FP RF读出端。运算延迟为N段时，相关FP指令进入EX的最小间隔为N+1；各运算的N见fpu-spec 5.3。

**整数域。** FP访存地址、FCVT.S.W[U]/FCVT.D.W[U]和FMV.W.X的整数源必须使用整数前递。FCVT.W[U]与DIV必须共用结果占用和写回机制，两者不能同时执行。

**标志和状态。** 每条已提交FP指令的flags必须在结果返回时并入fflags，在MEM完成的操作于提交时并入。写FP寄存器的指令必须在提交时把FS置为Dirty；flags非零的其他指令在flags并入时置Dirty。中断和异常不等待已提交的运算；陷阱程序访问上述CSR时按第4项等待。

**访存。** FLW/FSW沿用整数访存流程，FLW在WB写FP RF，FSW数据在EX读出。FLD/FSD必须先低地址字、再高地址字，作为一条指令提交；中间不得提交其他指令、响应中断或接受新的cache维护请求，两次都成功后才写FP寄存器。FLD/FSD在EX停留两拍，同组较年轻的指令随高字离开EX（fpu-spec 5.5）。必须按fpu-spec 5.5处理自然对齐、逐拍错误和部分store。不承诺64位原子访存。

## 6. 错误处理

6.1 必须按最老指令精确陷阱：故障项及年轻项不提交，已更老项可提交；mepc必须指故障PC，mtval必须按旧核规则。取指/跳转目标不对齐cause0、取指访问1、非法2、EBREAK3、load不对齐4/访问5、store不对齐6/访问7、M态ECALL11。非法mtval=编码、EBREAK=PC、地址异常=地址、其他0。

6.2 中断必须沿旧核MEIP/MSIP/MTIP、mie/mstatus使能、direct/vectored和MRET恢复语义，只在W级接收，不得切开已开始的总线访问、设备访问、FENCE.I或FLD/FSD。每拍在W级产生架构副作用之前判断：最老的同步异常优先，然后按MEIP>MSIP>MTIP选择中断。接收中断的那一拍退休数为0，mepc为最老的未退休PC。W级没有有效指令，或者异常正在等同组较老指令退休时，不接收中断。

尚未提交的DIV和FP运算必须随中断或冲刷取消；已提交的必须完成并写回，不阻止接收中断。WFI退休后停取指，任一mie允许的pending唤醒，MIE决定是否进陷阱。

6.3 WFI必须提交后停取指，任一使能中断等待（无论MIE）恢复。寄存重定向必须按年龄优先于年轻重定向，不能等待D$握手才冲刷。FP算术异常必须仅置fflags，不陷阱。

6.4 PMA违规必须不发总线；填充错误必须返回访问异常、不置行有效且收完剩余beat。脏写回B错误必须置APB错误状态、地址及中断，后续填充继续，遵循旧契约；已退休可缓存store因APB维护失效其行而在写入阵列前重新写分配时，填充AXI错误按同一APB错误状态/中断异步上报；不得新增超时、重试、校验或恢复路径。

## 7. 性能与资源指标

设计频率为150 MHz。整核探针在165 MHz约束（6.061 ns）下、每个设计用PDS默认种子跑一次，6种配置必须都没有setup/hold违例；卡144（78977389，RTL与c226bc0c相同）的实测估算频率为165.4～171.4 MHz（docs/reports/2026-12-02-timing-cpu2-six-configs.md）。整片频率不属于本规格，由集成本IP的SoC规格规定。

含L1时的资源上限和实测值如下。CoreMark使用xPack GCC 15.2.0和正式编译选项（`-O2 -funroll-all-loops -finline-limit=600 -falign-functions=8 -falign-jumps=8 -falign-loops=8 -mbranch-cost=1`，`-march=rv32im_zicsr_zifencei_zba_zbb`，两种宽度相同，用户 2026-12-02 确认，docs/reports/2026-12-02-perf-cpu2-coremark-flags.md），周期从start_time到stop_time，总线无随机等待；三种FPU格式的CoreMark周期相同。PDS资源为卡144的 `u_core`（78977389，默认种子）。上限只对NONE规定，F/FD见fpu-spec 7.2。

| 配置 | LUT/FF/DRM/APM上限（NONE） | NONE | F | FD | CoreMark周期（10次迭代） | CoreMark/MHz |
|---|---|---|---|---|---:|---:|
| 单发射 | 9k / 5k / 30 / 4 | 6824 / 4646 / 24 / 4 | 8610 / 5685 / 24 / 6 | 11953 / 7577 / 24 / 9 | 2,499,588 | 4.001 |
| 双发射 | 14k / 7k / 34 / 4 | 8715 / 5207 / 25 / 4 | 10700 / 6252 / 25 / 6 | 13774 / 8144 / 25 / 9 | 1,628,922 | 6.139 |

完整负载的周期基准为c226bc0c上的测量（NONE，总线无随机等待）：CoreMark如上表（第33轮，5c5696e9，RTL与c226bc0c相同），NES单发射16,573,112、双发射12,259,837周期（第29轮，退休14,092,671条）；FP负载见fpu-spec 7.3。任何修改使其中一项比基准慢1%以上，必须先经用户确认；经确认的修改测量后更新基准。

F的资源目标见fpu-spec 7。L1命中时每拍必须接受一个普通请求，下一拍返回；提前load只有满足5.2的条件并命中时，相关延迟才是1拍。D$维护扫描从排空store队列和后台写回之后开始计：每组至多8拍（读tag 4拍，每个需要失效或清理的路另加2拍）；全clean时没有脏行的16组段只用1拍跳过；每个脏行另加读行4拍和该行写回到B响应的时间。

## 8. 验证要点

必须按cpu-v2-testplan逐条检查本规格1–7的条款；CPU/Spike逐条退休比对、架构测试、6种配置完整回归，以及配对、提前地址、FP等待和写回冲突、冲刷与精确异常的交叉测试必须通过。L1必须验证PMA、字节转发、背压、维护、失效与在途填充。F/FD集成必须同时通过fpu-testplan。周期和资源必须来自RTL仿真和PDS实测。

## 9. 待定事项

无。

## 10. 变更记录

| 日期 | 版本 | 变更/依据 |
|---|---|---|
| 2026-11-27 | v0.1-draft | 按用户批准的CPU v2规格阶段起草新IP；依据C2-I第四轮、C2-F2第二版，供协调者定稿 |
| 2026-11-28 | v0.2 | 依据 docs/design/2026-11-28-cpu-v2-interface-freeze.md 已决定状态及更正 C01，冻结接口、行为和两种CPU×三种FPU格式，Zba固定启用，更新模型估算、验证和实施依赖 |
| 2026-11-28 | v0.2 | 按用户决定将单发射固定为精简结构+Zba；双发射满配及NONE/F/FD固定结构不变，同步接口、验证、实施和模型结论 |
| 2026-11-28 | v0.2 | 用户确认：完成队列PC改为分配沿写入，完成源不带PC，完成写仲裁与模型口径不变（I04提问，见 docs/design/2026-11-28-cpu-v2-interface-freeze.md 实现补充） |
| 2026-11-28 | v0.2 | 用户确认：TAGE待写项占用时MEM/EX同拍训练，丢弃EX表写入（I01提问）；同规则用于fast gshare/BTB |
| 2026-11-28 | v0.3 | 用户确认：完成记录改为单发射NONE/F 8项、FD 16项，双发射全部16项，全部LUTRAM共享队列（M01扫描，docs/reports/2026-11-28-perf-cpu2-completion-window.md）；可缓存store准备即done、退休沿生效，LSU加store队列（4项，M02定稿），设备store保持头授权（A00 D01/D06，docs/reports/2026-11-28-perf-cpu2-model-conformance.md） |
| 2026-11-28 | v0.4 | 用户授权协调者定稿后端重写结构（docs/design/2026-11-28-cpu2-backend-microarch.md）：预测快照集中为sid索引快照表（用户选定）；完成队列按写口分组每拍全收、去掉固定延迟单元反压、单一最老异常寄存器；发射只依据寄存信用、EX/MEM只因等load真实数据停留。D$读口（3.7）与IB直通（5.1）按该记录第9节的模型数据另行定稿 |
| 2026-11-28 | v0.4 | D$读口：单发射单读口、双发射数据4 bank+tag每读口一份（M03模型：相对理想读口CoreMark W2 +0.471%，其余≤0.033%）；协调者按用户授权定稿 |
| 2026-11-28 | v0.4 | early结果单项保留：EX停留期间D$保留最新一项early读出（35FF），解决"early失败→EX停2拍→后一early过期"的自维持链（R1视觉W2实测）；协调者按用户授权定稿 |
| 2026-11-29 | v0.5 | 用户确认：TAGE取消D预读，解析后读表，每拍处理一条，另设一个待处理项，IB不再保存TAGE/base索引；训练从第t+3拍的查询起可见，比参考模型晚2拍，周期差计入0.2%验收，参考模型默认值不变；fast gshare与BTB规则不变（docs/design/2026-11-29-cpu2-predictor-microarch.md 5.1） |
| 2026-11-29 | v0.6 | 用户确认：RAS快照只保存组入口的栈顶、指针和计数，恢复时只写回栈顶，不重放第一条指令的前缀动作（两种配置相同，与参考模型一致）；gshare查询不再旁路当拍训练，表更新晚1拍可见；周期差计入0.2%验收（docs/design/2026-11-29-cpu2-predictor-microarch.md 第3、4节，docs/reports/2026-11-29-perf-cpu2-predictor-variants.md） |
| 2026-11-29 | v0.7 | 用户确认：单发射改为满配结构（取代v0.2精简结构）：TAGE4×512+gshare4096、BTB128字索引奇偶bank、RAS8、IB8+4、radix-4 DIV、HPM3–10，与双发射相同；单发射仍为64位8B对齐取指、2R1W RF、无晚执行、单LSU/D$单读口，TAGE只有EX一组训练、不设待处理项Q；快照表两种配置均32组。依据SP-C2模型点3.83 CM/MHz/9.0k LUT（精简3.71/6.4k），性能优先（用户2026-11-29） |
| 2026-11-29 | v0.8 | 用户确认：取消IB直通，ID只读头寄存器（卡115整核PDS：W1 −5.115 ns、W2 −8.223 ns，关键路径全部起于I$ RAM输出，no-early不足；周期代价见M04）；双发射等load时另一条管线无源依赖的指令独立前进（R2-P，视觉−0.79%，级数不变）。参考模型同步改为不直通、ID发射条件按微架构6.1/6.3只用寄存状态、DIV按规格时序（docs/design/2026-11-28-cpu2-backend-microarch.md 第6.1、9节） |
| 2026-11-30 | v0.9 | 用户确认设计原则：先保性能、资源最少，小的性能损失换显著的资源节省优先；取消根扇出 ≤8/叶 ≤16、使能 ≤16 位分区等固定实现预算，时序只按 PDS 165 MHz 实测整改（级数与器件、工艺、综合算法相关） |
| 2026-11-30 | v0.10 | 用户确认：取消gshare，F1按BTB命中预测跳转，TAGE在F2纠正（CoreMark W1 −0.20%周期，F2纠正空泡被IB吸收）；HPM改为4个可选计数器（3–6），只实现事件4/9/11/12/13/14/16，事件9扩大为load/MUL/CSR数据等待，删除dc_wb_event。TAGE由4表改为2表（历史12/96）：CoreMark +0.07%、NES 12帧 +0.03%周期（docs/design/2026-11-30-cpu2-rewrite-microarch.md 精简评估） |
| 2026-11-30 | v0.11 | 用户 2026-11-30 授权协调者按“资源最少、时序最好、CoreMark 最高”自行决定设计，以下两项由协调者决定：① 双发射F1的条件分支方向改用TAGE基表方向位，不加RAM（W2 CoreMark −2.21%，NES +0.02%；单发射 CoreMark +0.09%、没有收益，保持v0.10行为）；② 同组WAW不配对（CoreMark中仅因WAW未配对的情况共2拍），省去同级写口的年龄比较。见docs/design/2026-11-30-cpu2-rewrite-microarch.md |
| 2026-11-30 | v0.12 | 协调者按用户 2026-11-30 的同一授权决定：JALR只进管线0，目标比较不再选择管线（卡124最差路径）。CoreMark周期不变（1,774,501），NES 12帧 +0.40%（14,540,314→14,598,047）。见docs/design/2026-11-30-cpu2-rewrite-microarch.md |
| 2026-12-01 | v0.13 | ① 5.2、5.5：提前load在EX重读、慢路径命中后重读MEM级地址、脏行后台写回，两种配置都使用（用户 2026-12-01 决定单发射也使用）。② 5.2、5.4：双发射MUL低32位延迟改为3；③ 5.2、3.10：双发射D$增加store查询用的tag副本（单发射仅 CoreMark −0.08%、NES −0.14%，不增加）；②③由协调者按用户 2026-11-30 的授权决定。④ 修复错误时补充的约束：提前load遇同字较老store时结果失效、I$填充前使被替换行失效、设备store占用AW时字段全部取自设备访问（docs/debug/2026-12-01-*.md）。旧编译选项下 CoreMark W1 2,597,794→2,585,367、W2 1,774,501→1,696,344 拍；NES W1 17,778,610→16,572,751、W2 14,598,047→12,259,622 拍。见 docs/design/2026-11-30-cpu2-rewrite-microarch.md |
| 2026-12-01 | v0.14 | 5.2：双发射中以x0为基址的load不再提前给地址，使提前地址加法器前的操作数选择成为一个8选1（卡 127 最差路径）。由协调者按用户 2026-11-30 的授权决定。CoreMark（1,677,924 拍）和 NES（12,259,558 拍）周期不变。见 docs/design/2026-11-30-cpu2-rewrite-microarch.md |
| 2026-12-01 | v0.15 | ① 1.1–2.3、4.2、5.2：固定实现全部RV32 Zbb（用户 2026-12-01 决定保留、精简并合入）。ANDN/ORN/XNOR、符号和零扩展、循环移位1拍，两条管线都支持；其余在M级完成，延迟3，只在管线0。CoreMark W2 5.960→6.013、W1 3.882→3.908（编译选项加_zbb），原Zba镜像和NES周期不变。② 2.3：目标未对齐的B/JAL不配对，管线1不再产生异常（卡129最差路径；由协调者按用户 2026-11-30 的授权决定，编译器不生成这类指令）。见docs/design/2026-11-30-cpu2-rewrite-microarch.md |
| 2026-12-01 | v0.16 | 用户2026-12-01确认docs/design/2026-12-01-cpu2-fpu-integration.md：① 删除晚执行、双发射4字节对齐取指和完成队列，2.2、2.3、3、4.2、5.1–5.6、6.2按已实现的按序流水和单训练事件更新；3.2–3.8的旧内部接口不再规定。② 5.6改为EX等待、操作数寄存、W级提交后运算、提交时预约FP写口，3.11增加FP trace。③ 5.4：BTB有效位移入RAM，复位后在I$初始化期间清零（dc621de8，周期不变）。④ 第7节改用实测值，设计频率150 MHz，探针在165 MHz左右即可（用户2026-12-01） |
| 2026-12-01 | v0.17 | 2.3、5.6：双发射的P原来只能与无相关的A同组，改为可与任何无相关的管线1指令（A、B、M）同组。这样不增加配对逻辑，FP程序的配对机会更多，NONE不受影响；代价是同组较老的分支或MUL要和等待中的P一起等。协调者先修改，用户 2026-12-01 了解取舍后决定保留。FV17对比（docs/reports/2026-12-01-perf-cpu2-fp.md）：W2/F总周期少0.97%，其中physics、Whetstone快1.62%、1.26%，matrix、vertex慢0.96%、0.98%；用户 2026-12-01 看过结果后决定不退回，规则定稿 |
| 2026-12-01 | v0.18 | 2.3、5.6：按docs/design/2026-12-01-cpu2-fpu-fd.md加入FD。FLD/FSD只能作为同组较老的一条，在EX停留两拍，低字和高字之间不响应中断、不接受cache维护请求；F和NONE不变 |
| 2026-12-02 | v0.19 | 用户2026-12-02确认：3.10、5.2、5.5：同步RAM同沿同址读写的读出值未定义（卡136厂商模型返回新值，UG040002 4.5禁止这种读写），RTL不得使用。D$脏位改放edrv32_ram_cpu2_cache_dirty，store写入阵列不再写tag，D$改用512×19的cache_tag，删除cache_dtag；与上一沿写入阵列的store在同一64位行的load按冲突处理；I$查询与同组tag写入同沿时按未命中处理；复位不再清脏位。CoreMark周期不变，NES W2 +0.05%，双精度Whetstone W2/FD +0.19%（RAM模型同时改为在同沿同址读写时返回错误数据）。见docs/design/2026-12-02-cpu2-ram-same-address.md |
| 2026-12-02 | v0.20 | 用户2026-12-02选择预读基址：5.2：提前地址直接取I型立即数（W1卡138的最差路径经过立即数格式选择）；双发射管线0的rs1读地址和提前基址旁路选择提前一拍寄存，ID中选择变化的load按普通访问完成（W2卡138的最差路径为IB头部→bank表→旁路选择→地址加法→D$地址，−0.629 ns）。见docs/design/2026-12-02-cpu2-early-base.md。待定事项的引用：FPU延迟/II已由fpu-spec v0.8定稿（F03） |
| 2026-12-02 | v0.21 | 5.5：写明D$ LRU只按服务于访问的命中查询更新。原RTL在store进入MEM后、下一条非访存指令进入MEM时，仍用之后的D级读出更新LRU（第24轮NES W1的周期差由此而来）。见docs/debug/2026-12-02-cpu2-dcache-lru-stale.md |
| 2026-12-02 | v1.0 | 用户2026-12-02确认按拆分方式定稿：7的资源表改为卡144六种配置的实测值，写明165 MHz探针的通过条件和实测频率；完整负载（CoreMark、NES、FP）以c226bc0c的周期为基准，慢1%以上须经用户确认；D$维护扫描的周期限值按RTL写定；整片频率交由SoC规格。删除待定事项C10 |
| 2026-12-02 | v1.1 | 用户2026-12-02确认CoreMark正式编译选项改为-O2组合（两种宽度相同；-O3多开的-fsplit-paths使指令数增加2.3%）；7的CoreMark周期基准改为W1 2,499,588、W2 1,628,922 |
