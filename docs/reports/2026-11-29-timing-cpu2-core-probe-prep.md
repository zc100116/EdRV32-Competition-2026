# CPU v2 W1/W2 NONE 整核 PDS 探针准备

测量 commit：`20022fef3`（含W1F `283c9eb0c`）；准备文件 commit 为本报告所属提交。器件 PG2L200H-6 FBB676，PDS目标6.061 ns/165 MHz，不生成位流、不上板。
代理工具：Yosys 0.70+219（5053d0e26），XC7 flatten/noiopad/noclkbuf/nobram；DRM/DSP内部不展开，全部数字含探针寄存器，不代表PDS资源/时序。
复现：`. ~/.local/opt/edrv32/env.sh` 后，分别 `flock /tmp/edrv32-sim.lock python3 fpga/scripts/measure_probe_cpu2_core.py 1`、末参数`2`各一次；输出 `build/pcore2/core{1,2}/paths.json`、`synth.log`及根目录`core{1,2}-summary.json`，大网表已删除。

| 工程 | 逻辑LUT（不含LUTRAM） | FF | LUTRAM原语（RAM32M/RAM64M） | LUTRAM折合XC7 LUT6 | DRM IP / DSP48E1 | 最差级数 / 可达终点bit |
|---|---:|---:|---:|---:|---:|---:|
| W1 NONE | 13521 | 7232 | 439（207/232） | 1756 | 25 / 4 | 28 / 18748 |
| W2 NONE | 21570 | 9469 | 698（402/296） | 2792 | 38 / 4 | 33 / 25939 |
每个RAM32M/RAM64M折合4 LUT6，另各1 SRL；深度按LUT/MUX/CARRY4/INV/RAM各一级。对比11-28临时报告：逻辑LUT 15522/38932、FF 10568/19600、级数26/34；旧报告并非稳定同一提交，不作单项改动归因。
两次ABC均打印`&mfs`不支持>15输入白盒、`Transformation has failed`，随后`Networks are equivalent`，Yosys退出0且CHECK为0问题；保留在日志摘要中，代理数字有此工具限制。

IP清单（✓为该工程需生成一种定义，实例可多份；LUTRAM组合读0拍，DRM同步读1拍、read-first、读禁用保持；名称和几何均已与全部14个CPU2 RAM包装核对）：

| IP名称 | 类型/深度×位宽 | W1 | W2 | 创建说明 |
|---|---|---|---|---|
| ip_lutram_cpu2_rf | LUTRAM 32×32 | ✓ | ✓ | [说明](../../fpga/ip/ip_lutram_cpu2_rf.md) |
| ip_lutram_cpu2_btb | LUTRAM 64×59 | ✓ | ✓ | [说明](../../fpga/ip/ip_lutram_cpu2_btb.md) |
| ip_lutram_cpu2_fast | LUTRAM 1024×2 | ✓ | ✓ | [说明](../../fpga/ip/ip_lutram_cpu2_fast.md) |
| ip_ram_cpu2_base | DRM 2048×2 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_base.md) |
| ip_ram_cpu2_base_train | DRM 4096×2 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_base_train.md) |
| ip_ram_cpu2_tage | DRM 256×16 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_tage.md) |
| ip_ram_cpu2_tage_train | DRM 512×16 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_tage_train.md) |
| ip_ram_cpu2_cache_tag | DRM 512×19 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_cache_tag.md) |
| ip_ram_cpu2_cache_dtag | DRM 512×20 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_cache_dtag.md) |
| ip_ram_cpu2_cache_lru | DRM 512×1 | ✓ | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_cache_lru.md) |
| ip_ram_cpu2_cache_data64 | DRM 2048×64，mask8 | ✓ | — | [说明](../../fpga/ip/ip_ram_cpu2_cache_data64.md) |
| ip_ram_cpu2_cache_data | DRM 2048×32，无mask | — | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_cache_data.md) |
| ip_ram_cpu2_cache_word_bank | DRM 1024×32，mask4 | — | ✓ | [说明](../../fpga/ip/ip_ram_cpu2_cache_word_bank.md) |

W1/W2共11/12种IP；completion包装共用RF IP，RAS8为FF，BTB为2×64项；两配置均TAGE，整数乘法综合推断。更新fast/RF/cache使用者说明；端口/位宽/深度/读延迟无冲突，无需改包装、顶层、约束或文件列表（各40源文件，59个核端口全连接）。
检查：`tools/check/verilog_style.py`覆盖两列表全部41个RTL和build header，0告警；层次引用/generate数组切片0，补充存储所有权扫描0多always对象。`verilator --lint-only -Wall -DSIM_MODE --top-module edrv32_fpga_probe_cpu2_coreN_top -F rtl/filelists/cpu2_probe_coreN.f`（N=1/2）各退出0/0告警；日志`build/pcore2/{inputs,lint1,lint2,flow-dry-run}.log`，Tcl双分支仅stub语法检查通过，未执行真实PDS。
用法：Windows本地`run_coreN.tcl`设置`edrv32_probe`为1/2、`edrv32_project_dir`为工程绝对路径、`edrv32_ip_dir`为IP根目录，然后`source {<仓库>/fpga/scripts/flow_probe_cpu2_core.tcl}`；从PDS bin可用的环境执行`pds_shell.exe -file run_coreN.tcl -work_dir <工程> -project_name cpu2_coreN`并重定向日志。工程下`../../EdRV32-Competition-2026`必须为仓库，IP为`<IP根>/<名称>/<名称>.idf`。
flow依次set_arch→IP生成/导入→Compile→ADS Synthesize→dev_map -detail→P&R→min_max最差200条时序；采用卡107第13轮参数并`-dc_duplication FALSE -generate_bitstream FALSE`，各阶段UTC开始/结束标记及`reports/stages.tsv`记录用时。
命令依据：PDS手册§5.2–5.4/6.7.1/9.2/9.7–9.9/9.12/9.14、ADS§4.1–4.2；缺项经协调者取得Windows PDS 2022.2-SP6.1 build138931实际help补齐（`build/coord/pds-cli-help.txt`），未猜命令。
需Windows确认：原生时序/详细map/P&R报告文件路径和格式，再提取WNS/TNS/WHS/THS/Fmax、setup200一行一条/20逐级、hold20、LUT/FF/DRM/APM/分布式RAM/层次资源、CLM占用和控制集；无独立资源导出命令，脚本只生成原生报告，不声称已导出精简表，缺字段记“未取得”。
IP生成结论：`ip_generate.exe -i <idf>`已由Windows help确认，flow会调用；首次仍需用户在GUI中按说明创建IDF及初始化文件，再由命令行重生成。PDS§4.4仅转引IP_Compiler_User_Guide；首次无GUI创建IDF及`-f` Tcl语法，需Windows执行时查该PDF确认。
