# 系统升级 + 保 root 计划（PLK110 / 一加 Ace 5 竞速版）

## 一、官方 ColorOS 17.0 适配计划（2026-10-01 从手机「软件更新」里读到）

| 开始推送 | 机型 |
|---|---|
| 10 月 8 日 | 一加 15、一加 15T |
| 10 月 16 日 | 一加 13、一加 13T、一加平板 3 Pro |
| 10 月 20 日 | 一加 Ace 6、Ace 6 至尊版、Ace 6T、Ace 6T 原神定制机 |
| **11 月** | 一加 12、Ace 5 Pro、Ace 5、Ace 5 至尊版、**Ace 5 竞速版**、Turbo 6/6V、平板 2 Pro/2 |
| 12 月 | 一加 11、Ace 3 系列、Turbo 6X 系列、平板 Pro/平板 |

备注（官方原文）：逐步推送，上述时间为「开始推送」而非全量；想尽快升级可在 软件更新 → 右上角 ⋯ → 尝鲜申请 → 新版本尝鲜 手动检测；计划可能变动。

## 二、保 root 的正确做法（已实测成功）

- root 方式：SukiSU Ultra（KernelSU 4.2.0）**LKM 模式**，补丁在 **init_boot**（boot 未改动）。
- **正确窗口**：OTA 安装完成、界面出现「立即重启」之后、点重启之前，执行：
  su -c "ksud boot-patch --ota --flash"（ksud 自动识别 KMI 并把 KernelSU LKM 写进未使用槽位，同时把原厂镜像备份到 /data/adb/ksu/ksu_backup_*）。
- **错误做法（踩过）**：在新 init_boot 刚写入、安装还在跑时打补丁 → OTA 回读校验发现 init_boot 与期望不符 → **安装错误**（进度从 100% 退回重来）。
  → 修复：用 ksud 备份的原厂新镜像把该槽位 init_boot 还原，安装重试即可成功。

## 三、升级前后要做的

1. 升级前：dump 两个槽位的 init_boot/boot 留存（本目录 bootbak/ 下），记录版本与内核；
2. 升级后：删掉三个数据侧配置（让新系统策略生效）：
   /data/system/refresh_rate_config.xml、/data/oplus/os/sys_dynamic_frame_config.xml、/data/system/oplus_vrr_config.json
   （模块会在下次 apply 时按新系统的系统份重建）；
3. 升级后：确认 ko 是否按新内核自动选对（resolve_ko.sh 用 uname -r 匹配）、verified 是否为 1；
4. 若新内核没有对应 ko：把 uname -r 与 /proc/kallsyms 给我，按流水线重编（build_module.py + verify_ko.py + 新 CRC 表）。

## 四、备份与回退

- bootbak/（本目录）：init_boot_b.img、boot_b.img、两个槽位的指纹与版本信息；
- 手机上 ksud 也各留了一份原厂镜像：/data/adb/ksu/ksu_backup_*；
- 降级/回退正式版一般会清数据；升级通常不清数据，重要数据仍建议先备份。
