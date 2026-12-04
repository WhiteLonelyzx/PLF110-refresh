ko/ 目录说明（多内核 / 多固件支持）
=========================================

目录结构：
    ko/<完整内核版本>/PLF110_144_Mode.ko

例如：
    ko/6.1.134-android14-11-o-gdc14497d02db/PLF110_144_Mode.ko   ← ColorOS 16 C.60 现用

加载逻辑（resolve_ko.sh）：
    1. 先看 /data/adb/plf110_refresh/ko_override（手动指定，可用于测试）
    2. 再用 uname -r 做【完整版本】精确匹配
    3. 再按【同 KMI 前缀】匹配（如 6.1.134-android14-11，忽略 -o-g<hash> 构建号）
    4. 都匹配不到 → 什么都不加载，系统保持原样（不会乱挂、不会崩）


面板驱动偏移：v7.3 起开机自动适配，不用再收集
=============================================
内核模块要 hook 的面板函数（get_mode_enum / mtk_panel_ext_param_set /
panel_doze_enable / panel_doze_disable）与锚点 lcm_get_modes 在同一个 ELF 段里，
只需要它们相对锚点的段内偏移。v7.2 及以前这些偏移是编译期写死的，固件一换面板
驱动的函数顺序就可能变，模块会打印 verified=0 并进入只读模式（144 档不生效）。

v7.3 的做法（panel_adapt.sh，post-fs-data 阶段自动执行）：
    1. 本内核 CONFIG_KALLSYMS_ALL=y，面板驱动里的 static 函数会带着模块名出现在
       /proc/kallsyms：  ffffffd5609cca98 t lcm_get_modes [aa600_p_3_a0025_vdo_panel]
    2. kptr_restrict=2 时地址被打成全 0，脚本临时置 0 读一次，读完立刻恢复原值
    3. 一次遍历把所有面板模块的 5 个符号取出来，算出若干组候选偏移
    4. 候选通过 insmod 参数 panel_flavors=set,enum,en,dis[;...] 传给模块，模块再用
       内核自己的 ext->funcs->ext_param_set / ->doze_enable 指针交叉校验，只认匹配的
       那一组；对不上就保持只读 —— 给错候选也不会改坏显示

手动查看/刷新：
    sh /data/adb/modules/plf110_refresh/panel_adapt.sh          # 重新推导并刷新缓存
    sh /data/adb/modules/plf110_refresh/panel_adapt.sh cached   # 只看缓存
    cat /sys/module/plf110_144_mode/parameters/panel_flavors    # 模块当前收到的候选
    tail -n 30 /data/adb/plf110_refresh/adapt.log               # 推导过程日志


什么情况下才需要为别的内核编一份 .ko
==================================
Android 内核（CONFIG_MODVERSIONS=y 且未开 CONFIG_MODULE_FORCE_LOAD）要求模块对自己
导入的每个内核符号提供正确的 CRC，对不上会直接拒绝加载（dmesg: disagrees about
version of symbol …）。这个校验在【模块加载前】就发生，模块自己无法绕过，手机上也没有
办法重算（本内核未开 PROC_KCORE，读不到内核里的 CRC 表）。所以：

    · 同一 KMI 内的固件更新：一般可直接用现有 .ko（CRC 不变）
    · 换了内核版本/KMI：需要用那个内核重新编译一份 .ko 放进 ko/<该内核版本>/

要新增一个内核版本：
    1. 从该固件的 boot/init_boot（或已 root 的手机）拿到：
         - 内核版本字符串（uname -r 或 boot.img 里的 vermagic）
         - 内核符号表与 CRC（/proc/kallsyms 转储，或内核 Image / Module.symvers）
    2. 在构建根用工具链编译：
         python tools/prepare_headers.py
         python tools/build_module.py --vermagic "<该固件的完整内核版本>" --clang ... --lld ...
         python tools/verify_ko.py                 # 必须 RESULT: PASS
       （面板偏移已改为运行时自动推导，不再需要 emit_panel_offsets.py；
         它仍保留用于核对/离线生成）
    3. 把产物放到模块里：ko/<该固件完整内核版本>/PLF110_144_Mode.ko
    4. 重新打包模块 zip，刷入后重启，确认 status 里 verified=1、active_fps=144


评论区 / 用户想支持自己的内核版本时（发给作者的清单）
=====================================================
在手机上 root 执行模块目录里的 collect_kernel_info.sh（v7.3 新增），一条命令产出：

  /sdcard/PLF110-新内核适配材料/
    kallsyms.txt          符号名 + 地址（脚本会先临时解除 kptr_restrict 再还原，避免地址全 0）
    kernel.config.gz      内核配置（判断 MODVERSIONS / FORCE_LOAD / KALLSYMS_ALL）
    PLF110-诊断信息.txt   机型 / 系统 / KMI / 面板符号 / 适配日志 / 候选偏移 / 模块状态
    分区名列表.txt        用于导出 boot.img 时确认分区名

还需用户手动补一样：boot.img（内核镜像，符号 CRC 的字节只在这里；官方固件包里取最干净）。
若用户自己在编译内核，给 Module.symvers + .config 即可，省掉 boot.img。

作者拿到后按上面的步骤编译，把产物放进 ko/<完整内核版本>/ 重新打包即可，模块本身不用改。

风险控制：
    · 上一次开机若是内核 panic / watchdog / 硬复位 → post-fs-data 会自动建 disable 并拒载
      （代价只有一次重启；删除 disable 文件重启即可重试）
    · 想临时只读验证：touch /data/adb/plf110_refresh/inert 再重启（dry_run=1，不写显示寄存器）
    · 面板结构校验不过（verified=0）时模块自动只读，绝不修改显示时序
    · 150/165Hz 是同一套 htotal/vtotal 下的面板超频（只抬像素时钟与 DSI 链路：144=1394Mbps/vfp54、150=1452Mbps、165=1600Mbps）：默认关闭，只有工具 12/13-试150/165Hz 显式开启才生效；3 分钟不确认自动回 144（7.5.0 起）

6.1.157-android14-11-o-ga05da223fb30  (ColorOS 17 / Android 17，2026-11-07 适配)
  与 gc2dad16 那份代码相同，仅 vermagic 换成新内核；面板结构仍由运行时扫描适配。
