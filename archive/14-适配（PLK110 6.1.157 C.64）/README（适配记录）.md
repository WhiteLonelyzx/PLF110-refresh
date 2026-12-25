# PLK110 / 6.1.157（C.64）适配记录

完成时间：2026-09-26
对方：酷安 私信用户（机型 PLK110 / 系统 PLK110_16.0.3.502(CN01) / OTA PLF110_11_C.64）
成果：PLF110 刷新率四档-v7.3-合并模块（含C.60+C.64双内核）.zip（83,362 字节）

## 一、最终交付

| 项目 | 值 |
|---|---|
| 包名 | PLF110 刷新率四档-v7.3-合并模块（含C.60+C.64双内核）.zip |
| SHA256 | 1740ea13b5486e6998aa3a1e00b9416f58d0194dfa6fcd2660d0adaff8812967 |
| C.60 ko | ko/6.1.134-android14-11-o-gdc14497d02db/PLF110_144_Mode.ko（md5 d1d029b84b1560b0，与发布版一致）|
| C.64 ko | ko/6.1.157-android14-11-o-gc2dad16af736/PLF110_144_Mode.ko（md5 7cc61e7fe27f3bea）|
| 校验 | verify_ko.py RESULT: PASS、missing CRC entries: 0、KCFI 16/16 |

## 二、适配流程（可复用）

1. 收材料：boot.img（必需）+ 一份"解除地址屏蔽后的符号表"（两种方式见 05-交付目录里的说明）。
2. 解 boot.img：tools/unpack_bootimg.py → kernel.lz4hc（v4 镜像）。
3. 解内核：04-新ko构建/lz4_legacy.py（纯 Python LZ4 legacy 解压，无需 lz4 模块）→ Image。
4. 取配置：04-新ko构建/extract_cfg.py（从 Image 内 IKCONFIG 提取并对比）。
5. 取 CRC：
   - 需要 /proc/kallsyms 里的 4 个区段边界（__start/__stop___ksymtab、__start/__stop___kcrctab，含 _gpl）
     + 每个导出符号的 __ksymtab_<名>；
   - 用 extract_crc_v5.py：索引 = (__ksymtab_名 - __start___ksymtab)/12，CRC = 读 __start___kcrctab + 索引*4；
   - 地址 → 文件偏移用 delta = addr(linux_banner) - Image 内 "Linux version" 偏移。
6. 编译：04-新ko构建/build_c64_v2.py —— 先备份源码与旧 ko，用新 CRC 改写源码 ____versions，
   build_module.py --vermagic "对方 uname -r"（注意 --lld 必须传 ld.lld.exe，传 lld.exe 会静默不链接），
   另存为 c64.ko，再把源码还原成 C.60 版本。
7. 校验：04-新ko构建/verify_ko2.py（把写死路径改成参数）→ 必须 RESULT: PASS。
8. 打包：04-新ko构建/pack_dual.py —— 把新 ko 放进模块树 ko/<新内核版本>/，重新打 zip。

## 三、关键发现（这次踩到的）

- 新版内核里内核自身的 __crc_ 符号不进 kallsyms（只有模块自带的才会出现）
  → 不能靠 grep __crc_ 拿内核 CRC，要拿 __ksymtab_ 系列。
- 第一次 kallsyms dump 地址全 0（未解除 kptr_restrict），且运行中采集含 BPF 动态符号，
  与镜像内静态符号表数量不一致 → 用"符号总数"定位符号表的思路不可靠。
- 纯 Python 也能解 LZ4 legacy（Android boot 内核镜像常用格式：magic 02 21 4C 18，4 字节块长前缀）。
- build_module.py 的 --lld 必须传 ld.lld.exe；传 lld.exe（通用驱动）会打印一行提示然后不链接，
  结果沿用旧的 .ko（表面成功、大小完全相同 → 极易误判）。
- __versions 结构：unsigned long crc（8 字节）+ char name[56]，每条 64 字节；解析要按 u64 读。

## 四、目录内容

    01-对方材料/      boot.img、kallsyms（地址全0，作废）、plf110-crc.txt、PLF110-诊断信息.txt
    02-boot解包/      kernel.lz4hc、Image（35,772,928 B）
    03-CRC提取/       kernel.config（9,116 行）、c64-crcs-35.json、c64-crcs-all.json（15,476 条）
    04-新ko构建/      lz4_legacy.py、extract_cfg.py、extract_crc_v3/v4/v5.py、build_c64_v2.py、
                      verify_ko2.py、pack_dual.py、PLF110_144_Mode.c64.ko
    05-交付（发给对方）/ 双内核模块 zip、需要补发的东西.txt、回复他的话/第二次补发请求（可直接复制）.txt
