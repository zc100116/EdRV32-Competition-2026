# CPU v2：D$ LRU 被其他字的阵列读出更新

1. **现象**：第 23 轮（8745fc19）NES W1/NONE 为 16572792 拍，第 22 轮（b9aa6941）为 16572761 拍。两个提交的 W1 RTL 只差 edrv32_cpu2_backend.v 的一行：提前 load 地址的立即数改为直接取 I 型字段。对 load 两种写法的地址相同，按设计周期不应变化。

2. **复现**：第 24 轮，两个提交各构建 W1/NONE 核级仿真，用 NES 参数（build/coord/sim-none-10.md 第 3 条）加 +TRACE 各跑一次，流式比较 trace。仿真主机，环境不记录。

3. **观察**：
   - 两个 trace 除周期数外完全相同。第一处周期不同在第 3505985 行：memset 循环（sw a1,0/4/8/12(a4)；addi a4,a4,16；bltu）中 `sw a1,0(a4)` 写 0x90060fa0（新行的开头），A 在 4997422 拍退休，B 在 4997440 拍，晚 18 拍，之后同一位置的退休都整体推后。
   - 这个 store 不命中，替换哪一路由 LRU 决定。非 load 指令在 D 级的阵列读出地址随立即数的写法变化：store 原来是基址加 S 型立即数，现在是基址加 I 型字段；分支原来是 B 型立即数，现在是 I 型字段。
   - 代码检查（没有看波形）：`m_fresh_r` 只在 E 级发出访存指令时（`e_fire_i`）更新。store 进入 MEM 后，下一条非访存指令（addi）进入 MEM 时 `m_fresh_r` 保持 1；此后阵列每拍按 D 级地址读出，`lru_upd_r <= lk_hit_w && (e_fresh_r || m_fresh_r || ...)` 用这些读出更新 LRU，组号来自 D 级地址，路来自与 E 级提前地址的 tag 比较。

4. **根因**：edrv32_cpu2_dcache.v 的 LRU 更新条件用 `m_fresh_r` 表示“本拍查询属于 MEM 级访问”，但 `m_fresh_r` 只表示 MEM 级访问的查询有效，在 MEM 换成非访存指令后不清零。cpu-v2-spec 5.5 没有写 LRU 的更新条件。

5. **修复**：新增 `m_look_r`：只在 E 级发出带 E 读的访存指令后（或 S_REPLAY 读出后）的那一拍为 1，LRU 的 MEM 条件改用它。cpu-v2-spec v0.21 5.5 写明 LRU 只按服务于访问的命中查询更新。命中判断和读出数据从来不受影响（MEM 级访问换成非访存指令后，`m_hit_o` 不被使用），只影响替换哪一路。

6. **防回归**：verif/block/cpu2_core/tb.sv 每拍检查 LRU 的每次更新都来自上一拍服务于访问的查询（提前 load 在 EX 第一拍、MEM 级访存且组号等于 MEM 地址的组号、S_CHECK、双发射 store 的 tag 副本），否则 FAIL lru update（cpu-v2-testplan v0.13）。第 25 轮（591daa8d）：修复后的 RTL 也报 FAIL lru update。逐拍打印（W1/NONE drain_load，第 748～763 拍）显示：MEM 的 load 不命中后进入 W，MEM 变空；W 请求在 S_CHECK 命中后，S_REPLAY 按规格 5.2 ③ 重读 MEM 地址（此时仍是刚完成的那次访问的地址），这次查询更新 LRU，检查因 MEM 无效而报错。这是检查写得过严：S_REPLAY 读属于规格允许的来源，更新的组和路与刚完成的访问相同。检查改为也接受上一拍为 S_REPLAY 的查询。修复前的 dcache 在同一检查下 W1/NONE、W2/NONE 各有 20 个 smoke 程序 FAIL（含 rv32ui-lw、sw 等），第 26 轮（d61720e1）：W1 三种配置全部通过（CoreMark 不变，NES W1 16572792→16573112，+320 拍）；修复前的 dcache 仍各有 20 个程序 FAIL，复现确认。W2 三种配置在随机程序、CoreMark、NES 和 FP 程序上仍报 FAIL lru update：代码检查发现 W2 中较老的分支在管线 1 误预测时，管线 0 的 load 离开 EX 时被取消（em0_valid_r 为 0），但 dc_e_fire_o 不含取消，这次 EX 读仍更新 LRU。这是错误路径上的真实查询，与其他推测访问一样无害；把 e_kill_w 加进 dc_e_fire_o 会让分支结果进入 D$ 的路径，所以不改 RTL，检查改为也接受上一拍从 EX 发出的访存（第 27 轮），FAIL 行打印各来源的状态。第 27、28 轮：W2 三种格式的 random-2/4/5/6/8 仍失败，打印显示查询来自 S_REPLAY，组号与当时 MEM 地址不同。S_REPLAY 的地址在 S_CHECK 时取自 MEM，replay_ok_r 只防止访存指令离开 EX；W2 中 EX 把非访存指令送入 MEM 时 em0_addr_r 也会变。重读的是之前 MEM 中那次访问的地址，只多一次对该行的 LRU 更新，结果不受影响（m_hit_o 只在 MEM 为访存时使用，下一条访存指令发出时 m_fresh_r 重新计算）。检查改为接受所有 S_REPLAY 查询（第 29 轮）。
   - 第 29 轮（c226bc0c）：Spike 全集 1559 个程序、7380 次运行、87233652 条退休全部一致；修复前的 dcache 在 W1/NONE、W2/NONE 各 20 个程序 FAIL，打印的来源全为 0（不是提前 load、MEM 中没有访存、上一拍没有发出、不是重读），正是修复去掉的那种更新。RTL 自 591daa8d 起没有改，第 27 轮（59a08128）的 smoke 六种配置、CoreMark（不变）、NES（W1 16573112，W2 12259837）和 40 行 FP（与基准相同）对它有效。

7. **同类排查**：双发射的 store 走 tag 副本（`st_sel_w = m_fresh_r && m_store_i`），MEM 中不是 store 时不成立，不受影响；`m_hit_o` 只在 MEM 级访存时使用。I$ 的 LRU 只在 F1 使用的取指命中时更新（`f1_use_i && hit_o`，代码检查），不经过类似的状态位。
