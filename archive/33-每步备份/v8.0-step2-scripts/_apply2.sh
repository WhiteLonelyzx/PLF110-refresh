#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
cp /data/local/tmp/v80_module.prop "$M/module.prop" && chmod 644 "$M/module.prop" && chown 0:0 "$M/module.prop"
echo "--- installed module.prop ---"
grep -E '^(version|versionCode)=' "$M/module.prop"
echo "--- restore 144 ---"
sh "$M/setrate.sh" 4
sleep 3
grep -o 'active_fps=[0-9-]*' /sys/module/plf110_144_mode/parameters/status | head -1
grep -o 'hi_enable=[0-9]*' /sys/module/plf110_144_mode/parameters/status | head -1
settings get secure oplus_customize_screen_refresh_rate
