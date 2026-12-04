#!/system/bin/sh
S=/data/adb/plf110_refresh
P=/sys/module/plf110_144_mode/parameters
echo "== 关键文件 =="
echo "hi.pref=$(cat $S/hi.pref 2>/dev/null)  hi.enable.prev=$(cat $S/hi.enable.prev 2>/dev/null)  hi.test=$([ -f $S/hi.test ] && echo yes || echo no)"
echo "== 模块 =="
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null)  hi_target=$(cat $P/hi_target 2>/dev/null)  mode165=$(cat $P/mode165 2>/dev/null)"
echo "avail=$(grep -o "avail=[0-9]*" $P/status | head -1)  active_fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1)"
echo "SF 模式数=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -E "vsyncRate=(144|145)\.00" | head -n 4
echo "== 设置 =="
echo "high_rate=$(settings get secure plf110_high_rate) caps=$(settings get secure plf110_caps_145) intent=$(settings get secure plf110_tier_intent)"
echo "== 开机日志（hi / insmod / hwc） =="
grep -E "hi:|insmod|hwc:|unsupported|load_ko" $S/autoload.log 2>/dev/null | tail -n 10
grep -E "hwc:|hi_enable" $S/adapt.log 2>/dev/null | tail -n 5
