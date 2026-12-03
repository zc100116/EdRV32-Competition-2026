# GPU v2 T：矩形纹理坐标按四舍五入移位

## 1. 现象

包级测试 `verif/block/gpu2_tile/package`（第 1 遍，aligned=False）在 fragment index=238 失败：矩形 2（单元 0 LINEAR、越界丢弃）tile 内 x=6/7、y=1 的一对，lane 1 的 tex0 为 `67b29c4b`，期望 `67b29c4c`；其余字段一致。

## 2. 复现

提交 c830339df，虚拟机 `python3 tools/regress.py full --path verif/block/gpu2_tile/package -j 1`（无种子）。

## 3. 观察

- 用 iverilog 单独仿真 `edrv32_gpu2_tile_rect` + `edrv32_gpu2_tile_rect_gen`：这一对送给 tex 的 s0/t0/s1/t1 = 622592/68655/786432/78017，与模型逐值相同，坐标通路无误。
- 用模型按两种移位计算 lane 1：取整（t>>8 = 304）得 `67b29c4c`，四舍五入（305）得 `67b29c4b`，与 RTL 相同。

## 4. 根因

规格 2.11（v0.40 起）：矩形 level k 的 Q8 坐标为 s、t **算术右移** 8+k 位。tex 的 `edrv32_gpu2_tile_tex_axis_shift`（lane 0）和 `edrv32_gpu2_tile_tex_axis_rect`（nearest 对的 lane 1）对矩形请求沿用了归一化坐标的 R 移位（半值远离零）；tex 单元测试 `verif/unit/gpu2_tile_tex/vectors.py` 的参考值也用了 `setup.shift`，所以单元级未发现。

## 5. 修复

- `axis_shift` 增加 `floor_i`：取整时负数的基数用 |m|−1 = ~m（不加 1），结果 c = (T + 2·sign) >> 1，与原来的 (T+1) >> 1 共用一个加法器；`axis_rect` 只服务矩形，固定取整。
- `tex_addr` 增加 `floor_i` 端口（A0 寄存），tex 接 `!f_normalized_r`。
- 同时把 `axis_shift` 中 32 位线性求最高位循环换成 `edrv32_gpu2_tile_msb`（时序规则 A1，此前漏扫）。

## 6. 防回归

- `verif/unit/gpu2_tile_tex/vectors.py`：矩形请求的参考值改为 `s >> (8+k)`。
- `verif/unit/gpu2_tile_tex_axis`：新增取整模式实例，对 amount 8..18 的每个用例检查 `axis_rect` 与取整模式一致、且等于 `m >>> A` 的符号和幅值；向量加入 30% 的小值（整倍数、−1 附近）。本地 iverilog：6000 例（其中 2246 例取整）通过。
- 包级测试的矩形用例保持不变（即失败用例）。

## 7. 同类排查

tex 中矩形与归一化坐标只在这两个移位模块分叉；LOD、级别选择与坐标取整无关。front 矩形单元的 s/t 为精确整数运算，已由上面的 iverilog 仿真核对。
