#!/system/bin/sh
S=/data/adb/plf110_refresh
P=/sys/module/plf110_144_mode/parameters
echo "== 设置 =="
echo "high_rate=$(settings get secure plf110_high_rate) trusted=$(settings get secure plf110_high_trusted) trial=$(settings get secure plf110_high_trial_until) state=$(settings get secure plf110_high_state) applied=$(settings get secure plf110_high_applied) intent=$(settings get secure plf110_tier_intent) sec=$(settings get secure oplus_customize_screen_refresh_rate) caps=$(settings get secure plf110_caps_145)"
echo "== 模块 =="
echo "hi_enable=$(cat $P/hi_enable) hi_target=$(cat $P/hi_target) mode165=$(cat $P/mode165) vfp=$(cat $P/vfp144)"
echo "fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1) link=$(grep -o "link=[0-9]*" $P/status | head -1) hop=$(grep -o "hopping=[0-9]*" $P/status | head -1) avail=$(grep -o "avail=[0-9]*" $P/status | head -1)"
echo "nothread标记=$([ -f /data/adb/modules/plf110_refresh/nothread ] && echo yes || echo no)  thread_prop=$(getprop sys.oplus.display.refreshrate.thread)"
echo "SF=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode)"
echo "== 日志尾 8 =="
tail -n 8 $S/sync.log
