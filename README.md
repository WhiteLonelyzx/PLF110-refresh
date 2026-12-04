## 下载

两个下载源，任选其一：

- **GitHub**：https://github.com/WhiteLonelyzx/PLF110-refresh/releases
- **备用（自建）**：https://lonixbox.xyz/mods/root/plf110/

> 两处内容一致；GitHub 打不开时走备用。

# PLF110（一加 Ace 5 竞速版）刷新率改造 · 资料汇总

> 设备：OnePlus Ace 5 竞速版 **PLF110**（MT6989 / 天玑9400e，6.77" 1080×2392 **120Hz 原生 OLED**）
> 系统：ColorOS 16 `PLF110_16.0.7.200(CN01)` / C.60，内核 `6.1.134-android14-11-o-gdc14497d02db`
> 根：SukiSU Ultra（LKM + init_boot），LSPosed 已装
> 汇总时间：2026-09-25

---

## 一、最终成果（实测可用）

**设置 → 显示与亮度 → 屏幕刷新率** 页面里的选项，已由原来的
`智能切换 / 标准刷新率 / 高刷新率` 换成 **60 Hz / 90 Hz / 120 Hz / 144 Hz** 四档，点哪档就真是哪档：

| 点选 | 写入档位 | 面板真实状态（内核实测） |
|---|---|---|
| 60 Hz | 2 | active_fps=60，DSI 1162 Mbps/lane |
| 90 Hz | 1 | active_fps=90，DSI 1162 |
| 120 Hz | 3 | active_fps=120，DSI 1162 |
| 144 Hz | 4 | active_fps=144，**DSI 1394**，帧间隔 7.03 ms ≈ 142 Hz |

> 165 Hz / 150 Hz **已验证不可用**：能锁频（模式、DSI 链路、扫描帧率都对），但画面花屏。
> 根因是**面板 DDIC 只有 4 个档位 profile（30/60/90/120）**，144 已是它的实际余量上限。详见 `06-面板驱动分析`。

---

## 二、目录说明

```
01-文档\                       全过程记录 + 早期三份分析报告
   设置刷新率四档-实现记录.md    ← 主文档（原理、代码、实测、165/150 根因、维护方法）
   144Hz完整方案-实测有效.md     早期 144Hz 方案
   厂商框架解析报告.md            ColorOS 刷新率框架解析
   诊断报告-给模块作者.md         给超频模块作者的诊断报告

02-内核模块\                   144Hz/150Hz/165Hz 屏超频内核模块（源码 + 编译产物 + 工具链脚本）
   src\PLF110_144_Mode.c        ← 已改造：注入模式可运行时切换 144/150/165
   src\plf110_panel_offsets.h   从设备面板驱动提取的结构偏移
   ko\PLF110_144_Mode_144-150-165.ko  当前版本（默认 144）
   ko\PLF110_144_Mode_旧版纯144.ko    旧版备份
   tools\                       独立构建/校验脚本（无需内核构建系统）
   构建说明.md

03-KernelSU模块\               把"设置里选的档位"真正落到面板 + WebUI/一键切档
   plf110_144_unlock\service.sh ← v6.2 同步循环（读设置 → 切 SurfaceFlinger 档位 → 校验）
   plf110_144_unlock\setrate.sh  命令行切档
   plf110_144_unlock\action.sh   管理器"执行"按钮循环切档
   webroot\index.html           SukiSU Ultra 里可打开的 WebUI（五个按钮）
   说明.md

04-LSPosed模块-设置页四档\      把设置页三行替换成四行（运行时注入，不改任何 APK）
   src\...\Hook.java            ← 注入 ScreenRefreshRateFragment
   stubs\...                     编译用 Xposed API 桩（绝不能进 dex）
   plf110-rate.apk               已签名安装包（就是手机上装的那个）
   key.jks                       签名密钥（storepass/keypass: plf110）
   构建说明.md

05-设置APK分析\                 设置 APK 抽丝剥茧的结果
   ScreenRefreshRateFragment.java / Controller / Utils / Enum（jadx 反编译）
   dexdump-*.txt                 dexdump 反汇编片段
   screen_refresh_rate_preferences_解码.txt   页面布局解码
   分析结论.md                   ← 键名、档位序号、为什么不能改包（sharedUserId）

06-面板驱动分析\                为什么 144 是上限
   get_mode_enum_反汇编.txt      DDIC 档位映射（只有 30/60/90/120）
   aa600_p3_符号表_模式相关.txt  面板驱动只有 4 个 disp_mode_*
   分析结论.md

07-脚本与配置\                  运维脚本 + LSPosed 配置库
   apply144.sh / setrate.sh / pick.sh / health.sh / revert.sh / switch.sh
   lsp_read.js / lsp_write.js    用 Node 读写 LSPosed 的 SQLite 配置（启用模块/设作用域）
   lsp_modules_config.db         当时生效的 LSPosed 配置库

08-原始资料\                    原始刷机资料与网盘地址索引

09-发布包\                      对外发布用（酷安发帖素材）
   PLF110-设置页刷新率四档-LSPosed模块-v1.0.apk     ← 自研，可直接发
   plf110_144_unlock-v6.2-KernelSU模块.zip        ← 自研，可直接发
   PLF110_144_Mode-144-150-165-内核模块.zip       ← 基于原作者 GPL 源码改造，需署名
   PLF110_144_源码与构建工具.zip                    ← GPL 要求随二进制提供
   发布清单-自己发 vs 贴链接.md                     ← 哪些自己发、哪些只能贴别人原帖、哪些不能发
   酷安发帖模板.md                                 ← 可直接粘贴的帖子正文
```

---

## 三、当前手机上装了什么（要复现/要卸载看这里）

| 位置 | 内容 | 作用 |
|---|---|---|
| `/data/adb/modules/plf110_144` | `PLF110_144_Mode.ko` | 内核模块：注入 144Hz 显示模式（可选 150/165，默认关） |
| `/data/adb/modules/plf110_144_unlock` | `service.sh`(v6.2) + `setrate.sh` + `action.sh` + `webroot/` | 同步循环：设置里选什么就切到哪档；WebUI 可手动切 |
| `/data/adb/modules/plf110_144_rate` | （`disable` 文件已建） | 早期"改刷新率表 XML"方案，**已停用**（它会把所有档位压成 120） |
| `com.plf110.refresh` (APK) | LSPosed 模块 | 把设置页三行换成 60/90/120/144 四行，作用域 `com.android.settings` |
| `/data/adb/lspd/config/modules_config.db` | SQLite | LSPosed 模块启用状态与作用域（已写入本模块 enabled=1） |

**卸载/还原**：

* 设置页恢复原样：LSPosed → 模块 → 停用「PLF110 刷新率四档」（或卸载 `com.plf110.refresh`）
* 面板恢复厂商策略：KernelSU → 停用 `plf110_144_unlock` 与 `plf110_144`，然后重启
* 万一进了花屏状态：`su -c 'echo 144 > /sys/module/plf110_144_mode/parameters/mode165'`，或直接重启（默认就是 144）

---

## 四、三条关键经验（踩过的坑）

1. **改设置 App 的包不可行**：`com.android.settings` 与平台共享 `android.uid.system`（UID 1000，781 个权限），重签名后 PMS 会因共享 UID 签名不一致拒绝该包 → 设置直接消失。所以改用 LSPosed 运行时注入（零改包、随时可关）。
2. **d8 编译内核模块/APK 的坑**：JDK 25 用 `-source 11` 产出的 class 会让 build-tools 34 的 d8 内部报错，必须 `-source 8 -target 8`；Xposed API 桩只能作为 `--classpath`，进了 dex 会被 LSPosed 判定模块非法并拒绝加载。
3. **165/150 花屏是硬件限制**：面板驱动的 `get_mode_enum()` 只识别 30/60/90/120 四档，任何 >120 都超出 DDIC 设计档位；144（链路 +20%）还在余量内，150（+25%）就崩。
