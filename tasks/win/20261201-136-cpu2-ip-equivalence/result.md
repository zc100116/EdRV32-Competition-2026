# 卡 136 结果

- HEAD：8cc913d0147f803184f312764cfc5f04b2932109；Model Technology ModelSim SE-64 vsim 2020.4 Simulator 2020.10 Oct 13 2020；IP来自卡135 w1d（只读）。
## 结论

包装 | RESULT | checks | errors
---|---|---|---
rf | PASS | 400000 | 未取得（RESULT未打印）
btb | PASS | 400000 | 未取得（RESULT未打印）
base | FAIL | 416383 | 43918
base_train | FAIL | 416383 | 43888
tage | FAIL | 416383 | 58640
tage_train | FAIL | 416383 | 58570
cache_tag | FAIL | 399999 | 58570
cache_dtag | FAIL | 399999 | 58570
cache_lru | FAIL | 399999 | 29354
cache_data64 | FAIL | 399999 | 44918
u24xu24 | PASS | 416365 | 未取得（RESULT未打印）
u53xu14 | PASS | 416365 | 未取得（RESULT未打印）
COLLISIONS 38494；DONE：有；12项中4项PASS、8项FAIL，未达到全部PASS的通过判据。
## 第一次不一致

以下为每个FAIL及紧随其后的两行输入原文，完整逐行记录见artifacts/equiv.log。
包装 | 首次不一致原文
---|---
tage | # FAIL tage time=81988000 expected=000000000000000000005932 actual=0000000000000000000090c0<br>#   wr_en=1 wr_addr=bbb wr_data=59cf7ad08fa490c0 wr_mask=ff rd_en=1 rd_addr=bbb<br>#   load=0 a24=2b73fa b24=ffffff load_a=0 load_b=1 a53=1fffffffffffff b14=1ccd
tage_train | # FAIL tage_train time=81988000 expected=000000000000000000005932 actual=0000000000000000000090c0<br>#   wr_en=1 wr_addr=bbb wr_data=59cf7ad08fa490c0 wr_mask=ff rd_en=1 rd_addr=bbb<br>#   load=0 a24=2b73fa b24=ffffff load_a=0 load_b=1 a53=1fffffffffffff b14=1ccd
cache_tag | # FAIL cache_tag time=81988000 expected=000000000000000000025932 actual=0000000000000000000490c0<br>#   wr_en=1 wr_addr=bbb wr_data=59cf7ad08fa490c0 wr_mask=ff rd_en=1 rd_addr=bbb<br>#   load=0 a24=2b73fa b24=ffffff load_a=0 load_b=1 a53=1fffffffffffff b14=1ccd
cache_dtag | # FAIL cache_dtag time=81988000 expected=0000000000000000000a5932 actual=0000000000000000000490c0<br>#   wr_en=1 wr_addr=bbb wr_data=59cf7ad08fa490c0 wr_mask=ff rd_en=1 rd_addr=bbb<br>#   load=0 a24=2b73fa b24=ffffff load_a=0 load_b=1 a53=1fffffffffffff b14=1ccd
cache_data64 | # FAIL cache_data64 time=81998000 expected=00000000eeda6b17bfd1b085 actual=000000009bc98797e2ae0078<br>#   wr_en=1 wr_addr=005 wr_data=9bc98797e2ae0078 wr_mask=ff rd_en=1 rd_addr=005<br>#   load=1 a24=949e87 b24=f9052a load_a=0 load_b=1 a53=0c48280f90cc7c b14=0000
base_train | # FAIL base_train time=82038000 expected=000000000000000000000000 actual=000000000000000000000001<br>#   wr_en=1 wr_addr=007 wr_data=7f90bcd64de83fe5 wr_mask=7c rd_en=1 rd_addr=007<br>#   load=0 a24=a671bb b24=7fd7e9 load_a=0 load_b=1 a53=1fffffffffffff b14=3f1e
cache_lru | # FAIL cache_lru time=82038000 expected=000000000000000000000000 actual=000000000000000000000001<br>#   wr_en=1 wr_addr=007 wr_data=7f90bcd64de83fe5 wr_mask=7c rd_en=1 rd_addr=007<br>#   load=0 a24=a671bb b24=7fd7e9 load_a=0 load_b=1 a53=1fffffffffffff b14=3f1e
base | # FAIL base time=82098000 expected=000000000000000000000001 actual=000000000000000000000003<br>#   wr_en=1 wr_addr=625 wr_data=019d51607a836097 wr_mask=f0 rd_en=1 rd_addr=625<br>#   load=1 a24=800000 b24=000001 load_a=0 load_b=1 a53=1f42e9744b6705 b14=360c
## 初始化设置

四个IP均INIT_EN=1、HEX；顶层INIT_FILE对应名称.dat，传入厂商模型的c_INIT_FILE为"NONE"，初始化参数内嵌在对应_init_param.v；原文及文件名见artifacts/init_check.txt。
## 脚本改动和补编原语

没有；四个路径及IP文件目录结构与脚本一致，原脚本执行一次，未重跑。
## 编译和运行告警

- vlog告警/错误：没有；运行时告警原文：# ** Warning: (vsim-3829) Non-existent associative array entry. Returning default value.（共32条，完整上下文见equiv.log）。
## 问题与偏离

- 8个同步RAM包装FAIL，两个组合读RAM及两个乘法器包装PASS；编译、加载和运行均完成，vsim退出码0，未改RTL、包装、测试平台、脚本或IP。
## 本地路径和复现命令

- worktree：G:/orca/p136/EdRV32-Competition-2026；编译目录：G:/orca/p136/equiv；完整输出：G:/orca/p136/equiv/run_full.log，均保留。
- G:/Program/modeltech64_2020.4/win64/vsim.exe -c -do "do G:/orca/p136/EdRV32-Competition-2026/tasks/win/20261201-136-cpu2-ip-equivalence/src/run_equiv.do"
