# GPU v2 像素 metadata/result 32×32 LUTRAM

| 项 | 固定设置 |
|---|---|
| 使用者 | `edrv32_gpu2_pix_color`，clk_gpu；32 个在途片元对信用 |
| 创建入口 | PDS IP Compiler → Memory → Distributed RAM → Simple Dual Port RAM |
| Component / Module Name | `ip_lutram_gpu2_pixel32` |
| 包装 | `rtl/tech/edrv32_ram_gpu2_pixel32.v` |
| 数据宽 / 深度 / 地址宽 | 32 / 32 / 5，读写相同 |
| 写口 | 上升沿同步写、整字 wr_en、无 byte enable |
| 读口 | 异步读、无输出寄存器、无时钟使能 |
| 初始化 | 关闭，不选文件；数据无复位 |
| 复位端口 | 高有效 rst，包装接 0 |
| 时钟端口 | wr_clk / rd_clk 均接 clk_i |
| 读写同址 | 不依赖未占用槽的内容；写后下一拍可读 |

端口必须为 `wr_clk/rd_clk/rst/wr_en`，`wr_addr[4:0]/rd_addr[4:0]`，
`wr_data[31:0]/rd_data[31:0]`。生成文件留在 Windows FPGA 工程，不提交到仓库。

前端使用 6 列 env metadata（PRIMARY、tex1、fog、coverage）、2 列输出 header
（depth、pair address、lane valid）、2 列最终颜色，共 10 实例；按各自消费者的地址独立读，
没有复制全部 metadata 来增加读端口。env metadata 读出先捕获，再进入反馈 env 或 fog；
输出 header/color 直接接 RMW 请求寄存器。所有 RAM→寄存器之间只有接线/常量位选。
32 个信用在输入接收时分配，到 RMW 接收后释放；包含算术在途和已完成但受反压的结果。
RMW 的 16 深 metadata 列另复用 [ip_ram_gpu2_queue.md](ip_ram_gpu2_queue.md)，不共用本 IP。

## 目标行缓存复用

`edrv32_gpu2_pix_row` 复用本IP，在AXI256和tile原生C/D/S之间保存一行32对像素。
C/D=16/16、16/24、32/16、32/24分别例化3/4/4/5列；字段独立整列写，共用5位pair地址。
只在对应load字段有效时写入，未载入字段在写入tile缓冲时强制为0；数据阵列不初始化或复位。
该用途不改变IP配置或端口。
