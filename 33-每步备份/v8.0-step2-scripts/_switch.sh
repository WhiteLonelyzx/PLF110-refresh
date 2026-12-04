#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
echo "== setrate 3 (120Hz) =="
sh $M/setrate.sh 3
sleep 3
grep -o 'active_fps=[0-9-]*' /sys/module/plf110_144_mode/parameters/status | head -1
echo "== setrate 4 (144Hz) =="
sh $M/setrate.sh 4
sleep 3
grep -o 'active_fps=[0-9-]*' /sys/module/plf110_144_mode/parameters/status | head -1
grep -o 'link=[0-9]*' /sys/module/plf110_144_mode/parameters/status | head -1
echo "== settings tier =="
settings get secure oplus_customize_screen_refresh_rate
