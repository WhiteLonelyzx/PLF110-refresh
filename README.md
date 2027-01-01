# PLF110 刷新率模块（144 / 145 Hz）

一加 Ace 5 竞速版（PLF110 / PLK110，天玑 9400e / MT6989）、ColorOS 15 / 16 / 17 的刷新率扩展模块（8 份 ko，覆盖 11 个 ColorOS 版本）：
在系统自带的三档之外，提供 **144 Hz** 与 **145 Hz** 两档，并可在 60 / 90 / 120 之间自由切换。


> 当前版本：**v8.2.1-beta（测试版，2026-12-26，WebUI 更新）**。144Hz 指纹解锁闪屏问题真机实测仍未解决，普通用户建议留在 v8.1.0；完整支持范围/未解项/后续计划见 Release 页面与附件发布说明。

## 组成

| 部分 | 说明 |
|---|---|
| `module/` | KernelSU / Magisk 模块脚本（开机加载 ko、档位对齐、钉档、145 切换） |
| `module/webroot/index.html` | 模块 WebUI（KernelSU 管理器内打开：档位切换 + 环境校验 + 状态卡） |
| `src/` | 内核模块 `PLF110_144_Mode.c` 与面板参数表 |
| `tools/` | 编译与校验脚本（符号、重定位、CRC、面板偏移提取等） |

## 安装

1. 刷入 Release 里的模块 zip（KernelSU / Magisk），重启；
2. 安装设置页扩展 APK，LSPosed 勾选并把作用域设为【设置】（v8.2.0-beta 及之后配套的 2.12-beta APK 还需勾选【系统框架】），重启或强停一次设置；
3. 设置 → 显示与亮度 → 屏幕刷新率，选择 60 / 90 / 120 / 144 / 145。


## 临时 root 版（独立分支）

KernelSU **late-load（临时 root）** 场景的独立模块 `plf110_refresh_tr`（不覆盖主模块，只做 144，不含 145）。
工作流与主模块一致（LSPosed APK 写意图 → `service_tr.sh` 切真实模式），差别只在执行时机：late-load 下 `post-fs-data.sh` 不执行，由 `late-load.sh` 推导面板偏移并 `insmod`，装完需点一次「软重启」。

- 当前：**tr3-BETA（BETA · 未实机测试）**，版本 `8.2.1-tr3`
- tr3 改动：`service_tr.sh` 删除全部 vendor HWC 重载与 145 逻辑；配置原子写入；确认框架有 144 档才写档位键
- 下载：<https://lonixbox.xyz/mods/root/plf110/tr3-beta/> ｜ GitHub <https://github.com/WhiteLonelyzx/PLF110-refresh/releases/tag/tr3-beta> ｜ Gitea <https://git.lonixbox.xyz/lonix/PLF110-refresh/releases/tag/tr3-beta>
- 审计报告与用法见 Release 附件（`04-audit-safety-report-tr3-BETA.md` / `00-README-release-notes-tr3-BETA.txt`）

## 关于 145 Hz

- 145 Hz 属于面板超频，**只对已验证内核开放**（白名单写在 `module/service.sh` 的 `VERIFIED_145_KERNELS`）；
- 不在白名单的内核自动只保留 144，不会尝试 145；
- 145 切换会重启一次显示服务，屏幕黑 1~4 秒，属正常；
- 想在不支持的内核上尝试 145：见 Release 附件里的 `PLF110-解锁145.sh`（实验，风险自负）。

## 已知行为

- 点击后约 2 秒防抖，连点只认最后一次；
- 60 / 90 / 120 约 4 秒生效；144 约 10 秒（要先对齐框架默认档与钉档名单）；
- 150 / 165 不可用：面板只有 30 / 60 / 90 / 120 四个 profile。

## 卸载

删除模块 + 取消 LSPosed 勾选 + 重启，即可完全恢复；`module/uninstall.sh` 会把相关设置复位。

## 许可

GPL-2.0-only。源码与构建脚本随 Release 提供；本项目为参考社区实现后的独立衍生版本。

## 链接

- 主页：<https://lonixbox.xyz>
- 下载区：<https://lonixbox.xyz/mods/root/plf110/>
