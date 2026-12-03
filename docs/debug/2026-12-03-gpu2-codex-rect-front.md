# 矩形前端：scissor 端点位宽与空记录后的 Z 运算

## 1. 现象

继承的未提交 `edrv32_gpu2_tile_rect.v` 还未接到 T 包。按规格新增单元测试时，
合法 scissor `(x=2,w=4095)` 与当前 tile 明明相交，却没有产生矩形作业。
修正该问题后，另一条非空矩形的 D16 Z 得到 `0xffff`，期望 `0x8d95`。

## 2. 复现

sim-vm，Verilator 5.051 devel v5.050-99-gf8fb1d664 (mod)，Python 3.8.16，
`python3 tools/regress.py full --path verif/unit/gpu2_tile_rect -j 1`。
固定种子 1，520 个规格用例；参考只使用像素中心不等式、整数仿射式和现有 Python
数值模型。初始实现是从 `gpu2-rw` 复制的在制快照，不能冒称它是某个已提交版本。

## 3. 观察与根因

- 原版第一例：`jobs=0 expected=2`，80 时刻失败。scissor 端点 `2+4095−1=4096`
  在 13 位 signed 中被解释为负数，随后 signed 比较误判空交集。
- 仅修 scissor 后，原随机序列第 28 例在 9035 时刻失败：Z `0xffff` 对 `0x8d95`。
  前一条空记录在 Z 串行移位完成前已经释放；`z_run_r` 未结束，下一条 S_HEAD
  装载与旧 `z_step_w` 同拍，数据 always 中后执行的旧移位覆盖了新输入。

## 4. 修复

- scissor 端点和相交候选改为 signed14，完整表示 `−1..8189`；保留同一套有符号
  空交集比较，零宽高自然为空。没有另加零宽高检查或兜底分支。
- 在 S_FREE 清除已有的 `z_run_r`，终止已释放记录的计算。无新增状态、寄存器或拍数。
- 修正继承文件 `unused_w` 拼接位宽，去掉被与零后假用的 dx 位。

## 5. 防回归与同类检查

RC02 分别覆盖 x/y 端点超过 4095、零宽/高；RC05 增加空矩形后紧接不同 Z 的
非空矩形定向序列。RC01–RC05 全部逐位通过，RTL lint/风格 0 告警。
scissor 两轴是相同结构，一起修正；其余串行纹理/LOD计算只在 S_UNIT 运行，
且每次 S_LOAD 初始化，未发现同一种跨记录残留计算。

日志：本地 `build/codex173/rect/rect-baseline-run.log`、`rect-z-failure.log`、`run.log`。
重现原错可在修复提交中分别恢复端点 13 位 signed，或去掉 S_FREE 对 z_run 的清除；
上述同一测试会失败。此结果只证明前端单元，不能代表整包矩形已实现。
