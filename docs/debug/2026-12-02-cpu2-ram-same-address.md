# CPU v2：cache 使用同沿同址读写时读出的 RAM 数据

1. **现象**：卡 136 在 ModelSim 中逐拍比较 RAM 包装的 FPGA_MODE（PDS 生成的 IP 和厂商原语）与 SIM_MODE（行为模型）。8 种同步 DRM 包装都不一致，每种打印出的第一处都是同一时钟沿读写同一地址：厂商模型返回新值，行为模型返回旧值。核级仿真此前都按旧值模型运行，全部通过。

2. **复现**：开发分支，Verilator 5（仿真主机，环境不记录）。
   - 卡 136：任务卡 tasks/win/20261201-136-cpu2-ip-equivalence，结果提交 f8a99f18，ModelSim SE-64 2020.4。
   - 核级：`python3 tools/cpu/build_cpu2_tests.py --suite isa`，然后 `python3 tools/cpu/run_cpu2_core.py --width <1|2> --format NONE --program <ram_collide|fetch_collide>`。修复前的 RTL 配合会返回错误数据的模型：只错数据为 refs/exp/ram-undefined-data（9ffe8c7f），只错 tag 为 refs/exp/ram-undefined-tag2（2cff0408）。这些引用只在本地仓库，没有推送。
   - 随机等待用 run_cpu2_core.py 的默认参数（+STALL_MAX=12），默认种子。

3. **观察**：
   - UG040002 V1.2 第 4.5 节：SDP 模式禁止同时对同一地址读和写，必须由用户逻辑避免。
   - 第 16 轮（所有 RAM 都返回取反的旧值）全部通过。store 写入阵列时同沿写同一路的数据和 tag，查询读同一行时也读到同一组的 tag，取反后有效位为 0，于是变成未命中，数据错误被遮住。
   - 第 17 轮：只错数据时，ram_collide 在 W1/W2 的 NONE 和 FD 上都失败（tohost=00000005，W1 1209 拍，W2 1199 拍）。只错 tag 时，ram_collide 也失败，W1 上的 wb_irq 也失败（tohost=00000003，871 拍，原因没有分析）。
   - 第 19 轮：只错 tag 时，fetch_collide 在 W1、W2 上，不等待和随机等待各一次，都失败（tohost=0000053b）。按代码推算：C 行的 `j fail` 在 B 行地址执行，跳到下方 0x4000 处的全零区域，触发异常。没有看波形，也没有区分是 S_AR 还是 S_DONE 引起的。对照组（旧值模型）8 次运行都通过，fetch_collide 每次 ic_ar 17～68、ic_done 12～32。
   - 第一版 fetch_collide（第 18 轮）在 tag 错误模型下通过，周期与对照组完全相同：用除法推迟跳转，没有等待时，跳转生效已经晚于填充结束，很可能没有撞上 tag 写入。为此重写了测试，并增加了 COLLIDE 计数。

4. **根因**：
   - 规格条款：cpu-v2-spec 3.10 只规定同步 RAM 下一拍读出，没有规定同址读写；包装和 IP 说明写“返回旧值”，与 UG040002 4.5 不符。
   - `edrv32_cpu2_dcache.v`：`last_drain_addr_r` 只比较 [31:2]，而数据 RAM 按 64 位行读写；store 排空时 `tag_we_w[sq_head_way_w]` 每次都重写 tag。
   - `edrv32_cpu2_icache.v`：`S_AR`、`S_DONE` 写 tag 时，F1 仍可使用同沿读出的同组 tag。

5. **修复**：cpu-v2-spec v0.19。脏位放到新 RAM `edrv32_ram_cpu2_cache_dirty`，store 写入阵列不再写 tag；与上一沿写入阵列的 store 在同一 64 位行的 load 按冲突处理；I$ 用 `tag_wr_r` 使同组查询未命中。这样同址读写时读出的值都不会被使用。详见 docs/design/2026-12-02-cpu2-ram-same-address.md。

6. **防回归**：
   - 新增 `verif/block/cpu2_core/env/ram_collide.S`、`fetch_collide.S`，加入核级 smoke。
   - testbench 打印 COLLIDE 计数，用来确认测试确实撞上了同址读写。
   - 8 个同步 RAM 的行为模型在同沿同址读写时返回错误数据，所有核级测试都会受到检查。
   - 第 20 轮（原型 ea23bbc9）：六种配置自检、Spike 比对、NES 和 40 次浮点程序全部通过。

7. **同类排查**：
   - CPU v2 的其他同步 RAM：预测表和训练表有旁路，LRU 只影响替换，D$ 的填充和维护期间查询结果作废（代码检查）。
   - `verif/unit/cpu2_dcache` 测的是旧的 D$ 内部信号，文件列表仍引用已删除的 cache_dtag，本次没有改，留在清理项里处理。
   - GPU（卡 112 的 sdp72/sdp36 依据旧值）、旧核和 SoC 其他模块的 DRM 没有查。
   - 写入在冲突时是否正确，仿真无法证明，留待上板测试。
