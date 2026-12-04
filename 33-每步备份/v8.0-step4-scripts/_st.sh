#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "status: $(cat $P/status)"
echo "high=$(settings get secure plf110_high_rate) tier=$(settings get secure oplus_customize_screen_refresh_rate) state=$(settings get secure plf110_high_state) applied=$(settings get secure plf110_high_applied) caps=$(settings get secure plf110_caps_145) mvc=$(settings get secure plf110_module_vc)"
echo "panel: $(cat /proc/mtkfb 2>/dev/null | grep -i -m1 fps)"
echo "--- sync.log 尾 10 ---"
tail -n 10 $S/sync.log 2>/dev/null
echo "--- autoload 尾 6 ---"
tail -n 6 $S/autoload.log 2>/dev/null
