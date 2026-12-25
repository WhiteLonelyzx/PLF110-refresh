#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
echo "== module.prop =="
grep -E '^(version|versionCode)=' "$M/module.prop"
echo "== ko/scripts =="
md5sum "$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko" "$M/service.sh" "$M/setrate.sh"
echo "== kernel =="
grep -o 'verified=[0-9]*' $P/status | head -1
grep -o 'active_fps=[0-9-]*' $P/status | head -1
grep -o 'avail=[0-9]*' $P/status | head -1
grep -o 'link=[0-9]*' $P/status | head -1
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null)"
grep -E '^(hi:|hi modes:)' $P/diag
echo "== SF displayModes =="
dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -E '^ +\{id=[0-9]+,'
