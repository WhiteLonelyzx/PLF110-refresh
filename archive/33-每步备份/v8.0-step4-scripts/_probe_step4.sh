#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "== 模块 =="
grep -E "^(version|versionCode)=" /data/adb/modules/plf110_refresh/module.prop
md5sum /data/adb/modules/plf110_refresh/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko
echo "== 状态 =="
echo "  hi_enable=$(cat $P/hi_enable 2>/dev/null)  hi.pref=$(cat $S/hi.pref 2>/dev/null)  hi.test=$([ -f $S/hi.test ] && echo yes || echo no)"
grep -o "verified=[0-9]*" $P/status | head -1 | sed "s/^/  /"
grep -o "active_fps=[0-9-]*" $P/status | head -1 | sed "s/^/  /"
grep -o "avail=[0-9]*" $P/status | head -1 | sed "s/^/  /"
grep -o "data_rate=[0-9]*" $P/status | head -1 | sed "s/^/  /"
grep -o "link=[0-9]*" $P/status | head -1 | sed "s/^/  /"
grep -o "hopping=[0-9]*" $P/status | head -1 | sed "s/^/  /"
echo "== diag =="
grep -E "^(hi:|hi modes:|active table:)" $P/diag
echo "== 内核模式表 =="
sed -n "/^connector modes:/,/^trace:/p" $P/diag | grep "^  \["
echo "== SurfaceFlinger =="
dumpsys SurfaceFlinger --displays 2>/dev/null | awk "/^Display /{n++} n>=2{exit} {print}" | grep -E "^ +\{id=[0-9]+,"
echo "== dmesg (plf110, 最近 12 条) =="
dmesg 2>/dev/null | grep plf110_144_mode | tail -n 12
