#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
# 与 APK 点 145 行时的写入一致：档位意图 145 + 框架档位 4（极高）
settings put secure plf110_high_rate 145
settings put secure oplus_customize_screen_refresh_rate 4
settings put secure plf110_high_trial_until 0
echo "intent=$(settings get secure plf110_high_rate) secure=$(settings get secure oplus_customize_screen_refresh_rate)"
sleep 12
echo "fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
echo "mode165=$(cat $P/mode165)"
tail -n 4 /data/adb/plf110_refresh/sync.log
