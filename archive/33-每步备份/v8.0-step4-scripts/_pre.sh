#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
S=/data/adb/plf110_refresh
echo "== 模块 =="
[ -f $M/module.prop ] && grep -E "^(version|versionCode|author)=" $M/module.prop || echo "无 module.prop"
echo "build.id: $(cat $M/build.id 2>/dev/null || echo 无)"
echo "feat: $(cat $M/feat 2>/dev/null || echo 无)"
echo "customize.sh: $([ -f $M/customize.sh ] && echo 有 || echo 无)"
echo "backup: $([ -d $S/backup ] && echo 有 || echo 无)"
echo "ko 目录: $(ls $M/ko 2>/dev/null | tr "\n" " ")"
echo "== 管理器 =="
command -v ksud && echo "ksud OK" || echo "无 ksud"
command -v magisk && echo "magisk OK" || echo "无 magisk"
ls -l /data/adb/ksud 2>/dev/null | head -n 2
echo "== 模块参数 =="
P=/sys/module/plf110_144_mode/parameters
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null) hi_target=$(cat $P/hi_target 2>/dev/null) mode165=$(cat $P/mode165 2>/dev/null)"
echo "status: $(grep -o "installed=[0-9]*\|verified=[01]\|avail=[0-9]*\|active_fps=[0-9-]*\|link=[0-9]*\|hopping=[0-9]*" $P/status 2>/dev/null | tr "\n" " ")"
echo "== 设置 =="
echo "tier=$(settings get secure oplus_customize_screen_refresh_rate) high=$(settings get secure plf110_high_rate) caps=$(settings get secure plf110_caps_145) feat_set=$(settings get secure plf110_feat) mvc=$(settings get secure plf110_module_vc)"
echo "== 框架 =="
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
echo "== 面板 =="
cat /proc/mtkfb 2>/dev/null | grep -i -m2 fps
