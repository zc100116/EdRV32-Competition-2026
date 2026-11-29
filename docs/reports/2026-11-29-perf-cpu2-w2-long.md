# CPU2 W2 预测器补丁合入后长程序周期

导出 commit：`cb092b4ed4a337b12350f53123f9d1505fcdf603`，已含 R2-T `47e6b1ae7`、R2-B `0b9a6f279`、正式 M-EA `b533352f2`；全部 RTL/模型取自该提交的干净导出，未使用共享工作树未提交内容。
配置：W2、FPU NONE、RV32IM_Zba、CoreMark ITERATIONS=10；CQ16、SQ4、MemorySystem、banked4、ib_bypass=True、IcacheProbe(1)、registered_margin=True；无 G/P。
环境：sim-vm，Verilator 5.051 devel（v5.050-99-gf8fb1d664）、Python 3.12.12、xPack objdump 2.45；输入由 GCC 15.2 构建；纯周期仿真，无器件/速度等级/频率约束。
输入：RTL 直接复制 R1 保留的 `build/coord/r1-b-observe/<程序>/mem.hex`；模型复制 `build/mea/b/inputs/<程序>/{coremark.elf,spike.log.gz}`，只解压 trace，不重编软件。
窗口沿用 R1/P-CYC：退休 start_time 至 stop_time；CoreMark `100049c0→10004a4c`，视觉/渲染均 `80000018→8000001c`；已用 ELF 的 nm 符号核对。RTL `+PERF_ONLY +MAX_CYCLES=20000000`，三个程序各运行一次。
正式模型：直接调用导出 `tools/cpu/run_model_conformance.py` 的 `model(directory,2,16,memory_system=MemorySystem())`，三个程序各一次；与 M-EA b 的逐文件 diff 显示 pipe_model.py 源码不同，因此未引用旧运行；本次三个周期及方向误预测数均与 b 列相同。
冻结 B RTL 引用 R1/M-EA 已保留数字，不重跑。差值百分比以本次正式模型为分母。

|程序|冻结 B RTL|本次 RTL|参考模型|本次 RTL−参考（拍；%）|本次−冻结 B（拍）|条件分支方向误预测 RTL/模型|
|---|---:|---:|---:|---:|---:|---:|
|CoreMark|1632908|1633199|1618624|+14575；+0.90046%|+291|10783/10325|
|视觉|1370560|1370538|1322533|+48005；+3.62978%|−22|30732/30617|
|渲染|551986|552011|536276|+15735；+2.93412%|+25|11350/11347|

0.2% 验收线不变：三个程序均超过该线；仅报告测量，不作归因。
RTL 临时只读 `count_tb.sv` 按 CQ 标签保存 EX/MEM 条件分支训练的 taken≠prediction，在窗口内该条件分支退休时计数，排除取消项；模型取 `direction_misses`，不混入目标错误或其他控制转移。
三次 RTL 均 `PASS performance window width=2`；正式模型三次正常完成；观察器 `--timing -Wall` 编译 0 告警。未修改 RTL/模型/测试，报告空白检查通过。

复现（脚本、观察器、完整日志和本次 JSON 在本机 `build/lw2/`；输入仍在 `build/mea/b/inputs/` 和 R1 保留目录）：
```sh
git archive cb092b4ed4a337b12350f53123f9d1505fcdf603 rtl verif tools | tar -x -C build/lw2/source
# 将 source、count_tb.sv、run.py、run_rtl.py、inputs 和 R1 三份 images 复制到 VM 独立目录。
cd /tmp/edrv32-lw2-task03b2/source
verilator --binary -j 1 --timing -Wall -Wno-PROCASSINIT -DSIM_MODE --top-module count_tb --Mdir ../obj-count -o sim -F verif/block/cpu2_core/files.f ../count_tb.sv
cd ..
PATH=/opt/xpack-riscv-none-elf-gcc-15.2.0-1/bin:/usr/bin:/bin PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3.12 run.py
/usr/bin/python3.12 run_rtl.py
```
原始结果：`build/lw2/results/<程序>-{rtl.log,model.json,command.json}`；运行汇总 `model.log`、`rtl-run.log`，编译 `compile-count.log`；本任务 VM 独立目录已清理，R1/P-CYC 保留数据未删除。
