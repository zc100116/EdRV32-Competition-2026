# CPU v2 predictor/TAGE prototypes (R2-P, 2026-11-29)
基线为 R2-A `e65a81306996b6078a3aee5d5ed17d75f3f18d5e` 快照；准备时 HEAD `22b10ba94b9722ac1b2d27712c558e77b091a19d`，三个目标模块与 HEAD 相同。
只改 build/r2p 副本和本报告；A1→A2→A3→B 依次叠加，各自 previous.diff；C1/C2 各从 base 开始。
Yosys 0.67+94 XC7 LUT6 代理，NONE，read_slang --keep-hierarchy；synth_xilinx -family xc7 -noiopad -noclkbuf -nobram。
无物理约束或速度等级，PG2L200H/PDS 未测，以下只作参考；ALU、branch、snapshot 等上游未计入，不能视作整核满足时序。
L 为含 LUTRAM 的 LUT；R/RAM 为普通 LUT 最差级数（上限7/2）；FF、进位分别计数。

| 步骤 | W | LUT/FF/LUTRAM/进位 | R/RAM LUT级数 | 验证 |
|---|---|---|---|---|
| base | 1 | 2400/354/296/24 | 9/8 | R2-A |
| base | 2 | 3213/484/296/33 | 11/11 | R2-A |
| base TAGE（含两update） | 2 | 4168/1003/0/29 | 19/18 | R2-A |
| a1 | 1 | 2385/354/296/24 | 9/8 | PASS |
| a1 | 2 | 3122/484/296/33 | 12/11 | PASS |
| a2 | 1 | 2133/354/296/22 | 10/9 | PASS |
| a2 | 2 | 2991/484/296/28 | 9/8 | PASS |
| a3 | 1 | 1863/290/296/22 | 10/9 | PASS |
| a3 | 2 | 2916/484/296/28 | 9/8 | PASS |
| b | 1 | 1734/290/296/22 | 8/7 | PASS |
| b | 2 | 2415/484/296/29 | 9/8 | PASS |
| c1 | 2 | 3008/1196/0/21 | 8/5 | PASS |
| c2 | 2 | 1531/792/0/16 | 7/1 | PASS |

| 步骤/W | train valid/taken → 各类存储（最大） | F1 PC → taken/target/RAS |
|---|---|---|
| a1/1 | 5✓/2✓ | 6✓/9超/9超 |
| a1/2 | 6✓/3✓ | 6✓/11超/12超 |
| a2/1 | 5✓/2✓ | 6✓/5✓/10超 |
| a2/2 | 6✓/3✓ | 7✓/5✓/9超 |
| a3/1 | 5✓/2✓ | 6✓/5✓/10超 |
| a3/2 | 6✓/3✓ | 7✓/5✓/9超 |
| b/1 | 5✓/2✓ | 6✓/5✓/8超 |
| b/2 | 6✓/3✓ | 7✓/5✓/9超 |
| c1/2 | 5✓/3✓ | —/—/— |
| c2/2 | 4✓/3✓ | —/—/— |

| TAGE | RAM→行捕获（≤2） | 事件→写表（≤7） | F2寄存/RAM→预测（≤7/2） |
|---|---|---|---|
| c1 | 5超 | 5✓ | 5✓/5超 |
| c2 | 1✓ | 5✓ | 4✓/4超 |

TAGE表采用展开后总数，包含update；R2-A正文3885 LUT/13进位为父层，展开为4168 LUT/29进位；C1/C2各仅一个update，均计入。
每种存储类别的 valid/taken 路径以及 R→R、RAM输出→FF 最差三条起点/终点/普通LUT数、逐项7/2级判据见 `build/r2p/paths.tsv`；完整链见各 results/*/requested-paths.json。
frontend 前提成立：当前 frontend:466–468/920–922/1758 的 fast1_ras 仅 unused；808/822、1405/1441 的清除PC为base/base+4；W1由698/1097/1037保证base对齐8B，W2清除分bank。
A2 只有一次栈顶数组选择、一次组动作和一次压栈写；A2/A3 与原基线逐拍比较 frontend 所用输出及RAS寄存状态（未使用的fast1_ras除外，slot1 target仅slot0未taken时比较）。
A1各2000拍验证当拍旧值/下一拍新值，W2另覆盖MEM+EX及pending占用（W1关闭MEM、pending不可达）；A2/A3/B各8000拍/配置，覆盖断言全命中；命令/日志在各tests/wN。
B只恢复{top32,ptr,count}，参考栈模型覆盖空/满、pop/push/pop后push和恢复+F1；frontend/snapshot未修改或综合。
C1/C2各29000个存活训练事件、24000次写表、5000次EX丢弃通过；核对次序、index/base、行数据/掩码、查询可见拍；C2当前/上拍base旁路命中10000/2500次，未选中来源触发4000次。
C1的8级寄存路径为event→update→记录，RAM→事件捕获5级；C2存储路径7/1级，但F2 RAM→预测仍4级超2；未为达标加拍、keep或新增旁路。
声明位数 W1/W2：frontend三份RAS payload少288/672 FF bit，RAM少0；复用已有saved top可另少64 FF bit。
snapshot逻辑RAS RAM少1536/7168 bit；按实际32深度wrapper声明少3072/7168 bit；slot0 action逻辑少32/64 bit，32位control wrapper宽度不变。
端口位数 W1/W2：predictor私有三payload少288/672；snapshot两payload加动作少196/452；frontend对外少0。
显式选择器位宽 W1/W2：context少96/224、恢复来源少96/224、前缀数据少128/256，加前缀count两层6/8，共326/712 bit；snapshot外置选择少0，RAM读选择数据宽度少96/224。
位数公式和声明位置见 `build/r2p/bitcounts.txt`；slot0前缀在副本 frontend:654–672，snapshot动作存储:244–251，frontend连接:1609/1617；F2纠正动作保留。
复现：`python3 build/r2p/prototypes.py`；`python3 build/r2p/test_predictor.py <a1|a2|a3|b> <1|2>`；`python3 build/r2p/measure.py <目录> <predictor|tage> <1|2>`。
TAGE复现：`python3 build/r2p/tage_prototypes.py`；`python3 build/r2p/test_tage.py <c1|c2>`；C1/C2各一份update，RTL-only `--lint-only -Wall` 0告警，命令在tests/w2。
路径复算 `python3 build/r2p/paths.py`；报告 `python3 build/r2p/report.py`；风格 `python3 tools/check/verilog_style.py build/r2p/{a1,a2,a3,b}/rtl/cpu2/edrv32_cpu2_predictor.v`。
逐拍表在 `build/r2p/notes.md`；sim-vm独立目录串行综合，初始可用13094 MiB/16核，每进程 `ulimit -v 2097152`，最高RSS186760 KiB；各results/*留日志/版本/映射JSON，运行后清理远端目录。
