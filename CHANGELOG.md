# 更新日志

## tr3-BETA — 2027-01-02（临时root版 · BETA · 未实机测试）

独立模块 `plf110_refresh_tr` / `8.2.1-tr3` / versionCode `821` / build.id `tr3-20270102`（不覆盖主模块 `plf110_refresh`）

> ⚠️ BETA：未经过实机测试，仅静态代码审计 + `bash -n` 语法校验。只做 144Hz，不含 145。

- **删除全部 vendor HWC 重载**（`service_tr.sh`）：只做 144 时没有 145 注入/摘除，内核与框架模式表恒为 5 条，不需要重启 HWC；有 KernelSU 时由 `ksud soft-reboot` 让 SurfaceFlinger 重新枚举，无 KernelSU 时由 `plf144` 兜底。
- **删除全部 145 路径**：`plf110_caps_145` 恒 0、`plf110_high_rate=145` 回落 144、`hi_enable` 恒 0、145 试用与 `mode165` 超频代码移除，`mode165` 只允许 144。
- 保留安全加固：`/data/system` 配置原子写入（临时文件+首尾标签校验+`mv`）、确认框架有 144 档才写档位键、`kill` 前校验 `/proc/PID/cmdline`。
- 审计：无 `dd` / `/dev/block` / `mount -o remount` / `fastboot` / `reboot`；`service_tr.sh` 无 `ctl.restart`；包内无 `system/` 等目录；系统份配置只读；ko 二进制不含块设备字符串。
- 下载：<https://lonixbox.xyz/mods/root/plf110/tr3-beta/> ｜ <https://github.com/WhiteLonelyzx/PLF110-refresh/releases/tag/tr3-beta> ｜ <https://git.lonixbox.xyz/lonix/PLF110-refresh/releases/tag/tr3-beta>


## v8.2.1-beta — 2026-12-26（BETA 测试版 · WebUI 更新）

模块 `8.2.1-beta` / versionCode `821` / build.id `821-20261226-webui2`　设置页 APK `2.12-beta` / `20`（未变）

> ⚠️ 测试版：144Hz 指纹解锁闪屏问题仍未解决；内核 ko / APK 与 v8.2.0-beta 完全相同，本版只更新模块脚本与 WebUI。

- **WebUI 全面重写**（`module/webroot/index.html`）：
  - 按钮对齐当前能力：智能切换 / 60 / 90 / 120 / 144 / 145（移除已废弃的 150 / 165）；
  - 145 只在 `plf110_caps_145=1`（验证内核白名单 ga05）时显示；点击先切 144 档再走 3 分钟试用，试用中出现「确认保留 145 Hz」；
  - 环境校验锁定（防别的机型/系统误用）：机型 PLF110/PLK110、系统 ColorOS 15/16/17、内核 ko 精确匹配、内核模块已加载且 `verified=1`；任一不满足 → 红色锁定面板并禁用所有按钮；
  - 状态卡：设备/系统、内核版本、ko 匹配、verified/hopping、系统设置值、面板实际帧率、链路、145 能力、高频档状态、`aod_vfp_fix` / `vfp144`；
  - 修复 SukiSU Ultra v4.2.1 上状态全 "-"、按钮灰色：`ksu.exec(cmd, callback)` 的回调必须是全局函数名字符串（改为注册 `window.__plfCbN` 并传名字），另加 15 秒兜底超时。
- `setrate.sh`：切档同步写 `plf110_tier_intent`（修复 WebUI 选 60/90/120/智能 被 service.sh 每轮钉回 144）。
- `uninstall.sh`：卸载补删 `plf110_caps_145 / plf110_feat / plf110_module_v / plf110_module_vc`。
- `hr_keep.sh` 默认高频档回退值 165 → 145、文案更新；`highrate.sh` 去掉 165 旧文案。
- `service.sh`：启动日志读 `module.prop` 版本（不再硬编码 v8.0.6）；`aod_vfp_fix` 判断兼容内核 bool 读回的 `Y`。
- `module.prop` description 精简去重。
- 真机验证：探测字段全部通过；setrate 60/120/144 切档不被抢回（INTENT 同步）；zip 49 条目全正斜杠，md5 `4CB527B23E2C2D12905669A8245AB511`。
- 已知未解：144Hz 指纹解锁闪屏/偏移依旧；`aod_vfp_fix` 的 dmesg 效果、`ofp_fix` / `enum_spoof` A/B、LHBM pressed-icon `0x78` 均未验证。
## v8.2.0-beta — 2026-12-20（BETA 测试版）

模块 `8.2.0-beta` / versionCode `820`　设置页 APK `2.12-beta` / `20`

> ⚠️ 测试版：144Hz 指纹解锁闪屏问题经真机实测**仍未解决**，仅建议愿意协助抓日志/做对照的用户刷；普通用户留在 v8.1.0。

- 仅 `6.1.157-ga05da223fb30`（ColorOS 17.0.0.101 F.37）内核 ko 更新到 **v8.2.2**：新增 `aod_vfp_fix`（AOD 退出厂商 porch 表写死 72 → 144 档 54 / 145 档 46；仅表头 `[..,180,72]` 且 `active_fps>=144` 时生效）、`ofp_fix`、`enum_spoof`、`aoddiag`。
- `service.sh` 开机后台等待模块加载后自动写 `aod_vfp_fix=1`（日志 `beta: aod_vfp_fix=1`），其它参数不动。
- APK 2.12-beta 新增系统框架两刀（`SystemRateHook`，注入 `system_server` 的 `android` 进程）：
  - `getKeyguardRefreshRateId()` → 返回 `mSupportMaxRefreshId`（144 机型=4），取消 ColorOS 17 锁屏默认 120 上限（`min(maxId,3)=3`）；
  - `allowFodHighRate()` → `false`，去掉 `PRIORITY_FOD_SHOW(130) → 120` 票（`getMaxRateIdInLimit144()` 对 maxId 4/7/8 硬限 120）；
  - 需在 LSPosed 管理器手动勾选【系统框架】+【设置】并重启；原设置页三档功能不变。
- 其余 7 份 ko、工具脚本、WebUI 沿用 v8.1.0；150/160/165 保持移除；145Hz 仍只对 `ga05` 开放。
- 修复 zip 打包路径（统一正斜杠），避免 KernelSU 展平文件名导致 `ko/` 缺失、144 失效。
- 已知未解：144Hz 指纹解锁闪屏/偏移仍存在；SystemUI/锁屏窗口 LP 是否另有 120 请求、ColorOS 17 两条 feature 开关真值、`aod_vfp_fix` 的 dmesg 效果、LHBM pressed-icon `0x78` 均未验证。

## v8.1.0 — 2026-12-19

模块 `8.1.0` / versionCode `810`　设置页 APK `2.11` / `19`

- 内核覆盖 3 → **8 份 ko**，覆盖 11 个 ColorOS 版本：ColorOS 15 全系 `6.1.115` ×5、ColorOS 16 `6.1.134` + `6.1.157-gc2dad16`、ColorOS 17 `6.1.157-ga05da223fb30`。
- 7 份 ko 使用同一份源码重建并逐份校验 vermagic / 导入符号 CRC / KCFI；`6.1.134` 沿用 v8.0.6 原件（无 `ofp_aod`）。
- 新增 `ofp_aod` 开关（默认关）：把厂商 OFP 的 AOD（熄屏）路径纳入保护，针对熄屏按指纹图标发绿。
- 145Hz 仍只对 `6.1.157-ga05da223fb30` 开放；150/160/165 已移除。
## v8.0.6 — 2026-11-16

模块 `8.0.6` / versionCode `806`　设置页 APK `2.10` / `18`

- **普通档位切换提速**：144/120/90/60 之间切换，实测从 5~15 秒降到约 4 秒。
  - 原因：同步逻辑里“切完等 10 秒复核”阻塞主循环；
  - 修复：10 秒复核移到后台子 shell，档位一变改 1 秒轮询；
  - 145 仍需重启显示服务，约 3~6 秒。
- 修复刷入包路径问题：zip 内使用反斜杠导致解压后 `ko/` 目录为空、模块装上不生效。
- 修复 145 切换导致系统重启：重载与选档改为同步执行并轮询等待 SurfaceFlinger。
- 修复重载振荡：settings 返回 `Broken pipe (32)` 被误判为“用户改档”。
- 修复 15 秒重载去重误伤：改为按原因去重。
- 设置页：点击后立刻只勾一行（不再出现多个蓝点）；切换结果有提示。

## v8.0.5 — 2026-11-15

模块 `8.0.5` / `805`　设置页 APK `2.9` / `17`

- 设置页点击即时勾选（只改 UI），2 秒防抖后真正切换；
- 切换结果提示“145 Hz 已生效”/“没切上去，已回退 144”，结果复查改为自动续查；
- 修复 APK 2.5 在 LSPosed 注入阶段初始化 Handler 导致设置页四档消失（改为懒创建）；
- 刷入包改用 Python 打包，确保 zip 内使用 `/` 分隔符。

## v8.0.4 — 2026-11-14

模块 `8.0.4` / `804`

- 145 Hz 只对已验证内核开放（`VERIFIED_145_KERNELS`），其它内核自动回落 144；
- 新增 `force_145` 标记：允许在未验证内核上手动解锁 145（配合应急脚本）；
- 降级安装需要确认：20 秒内按音量下继续，按音量上或超时取消；
- 模块自备份 + 开机自检；每次刷写都更新备份。

## 下载

- Release 附件：<https://git.lonixbox.xyz/lonix/PLF110-refresh/releases>
- 下载区：<https://lonixbox.xyz/mods/root/plf110/>
