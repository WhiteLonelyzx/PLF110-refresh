# ColorOS 17 升级与适配计划（2026-11-07 起）

## 0. 起点状态

| 项目 | 值 |
|---|---|
| 升级前系统 | PLF110_16.0.10.501(CN01) |
| 升级前内核 | 6.1.157-android14-11-o-gc2dad16af736（C.64） |
| root | SukiSU Ultra（KernelSU 4.2.0）LKM 模式，补丁在 init_boot，当前槽位 a |
| 模块 | v7.5.17（署名更正版），功能同 v7.5.16 |
| ko 支持 | 6.1.134（C.60）与 6.1.157（C.64）两份，按 uname -r 自动选 |

## 1. 升级前的必做备份（本目录 bootbak/ 下）

1. 两个槽位的 init_boot / boot 全量镜像（a/b 各 8MB / 64MB）；
2. 版本与内核指纹、槽位、ksud 版本、模块列表、三个刷新率配置的原件；
3. 手机侧 ksud 的原厂镜像备份清单（/data/adb/ksu/ksu_backup_*）；
4. 模块当前全部关键状态（tier/high/mode165/钉档条数/配置版本号）。

> 说明：10-01 那次升级时本目录的 bootbak 曾整体丢失过一次（原因未定位），这次备份**同时**存到本目录与 33-备份镜像 两处。

## 2. 升级流程（照 10-01 那次的正确姿势）

1. 设置 → 系统与更新 → 软件更新 → 检测 ColorOS 17 → 下载（预计 5~9 GB）；
2. 点「安装」→ 系统把新版本写进**未使用槽位**（本轮从 a 起，目标 = 槽位 b）；
3. **安装期间绝对不要动目标槽位**（上次我在安装中打 KernelSU 补丁 → OTA 回读校验失败 → 安装错误，已记录教训）；
4. 界面出现「**立即重启**」后（= 安装完成、校验通过），立刻执行：
   su -c "ksud boot-patch --ota --flash"
   → ksud 自动识别 KMI，把 KernelSU LKM 写进槽位 b 的 init_boot，并把原厂新镜像备份到 /data/adb/ksu/ksu_backup_*；
5. 校验：strings /dev/block/by-name/init_boot_b | grep -c kernelsu ≥ 1，且指纹变化；
6. 点「立即重启」→ 新系统 ColorOS 17 起来，root 应仍在（su -c id = uid=0）。

## 3. 升级后立刻做的收尾

1. 记录新版本号 / 新内核 / 新槽位；
2. 删掉三个旧的数据侧配置（让新系统的策略生效）：
   /data/system/refresh_rate_config.xml、/data/oplus/os/sys_dynamic_frame_config.xml、/data/system/oplus_vrr_config.json；
3. 检查 ko 是否按新内核自动选到：大概率**没有**（ColorOS 17 通常换内核），这时模块会处于「参数不存在、功能静默失效」状态 —— 属于预期，下一步处理；
4. 检查设置页：LSPosed 勾选是否还在、日志里有没有 "PLF110Rate: own rows ready"；ColorOS 17 可能改了 Settings 内部结构，APK 侧可能要跟着改。

## 4. 新内核的适配（本轮的核心工作量）

1. 从设备取新内核指纹：uname -r、/proc/version、/proc/kallsyms 里的关键导出符号；
2. 用现有流水线重建 ko（不需要完整源码，沿用我们「头文件桩 + 设备 CRC 表」的做法）：
   - tools/prepare_headers.py（按新内核的符号表生成桩头）
   - tools/build_module.py（交叉编译）
   - tools/verify_ko.py（真机 insmod 校验）
3. 生成新目录 ko/<新 uname -r>/PLF110_144_Mode.ko，更新 resolve_ko.sh 的映射（它本身按目录名匹配，直接放对目录即可）；
4. 真机验证：insmod 成功、verified=1、mode165 可写、144/150/165 三档切换正常；
5. 若新内核改了显示驱动（SurfaceFlinger / 面板时序接口），则要重新核对 mode 表注入点与 1035 参数 —— 这属于第二批工作。

## 5. ColorOS 17 可能带来的额外变化（逐项核对清单）

- [ ] 刷新率配置结构（refresh_rate_config.xml）版本号与条目变化；
- [ ] defaultRateId 第 4 位是否被重置；
- [ ] disableViewOverride 名单变化（钉档名单要重新生成，模块会自动做）；
- [ ] oplus_vrr_config.json 触摸空闲策略是否变化；
- [ ] sys_dynamic_frame_config.xml 温控阈值与动效条目是否变化；
- [ ] 设置页「屏幕刷新率」入口与选项布局是否变化（APK 行注入依赖它）；
- [ ] KernelSU/SukiSU 在 ColorOS 17 上是否被额外检测（AVB/完整性）；
- [ ] 游戏空间/超帧引擎等新功能是否与 144/150/165 冲突。

## 6. 发布计划

- 适配完成后发 v7.6.0（ColorOS 17 适配版）：模块 + APK（若改）+ 源码；
- 发布稿里写清「ColorOS 16 / 17 双支持」与内核对应关系（ko 目录按 uname -r 自动选）；
- 归档：本目录保留适配过程与产物，发布成品进 26-（新版本号目录）。
