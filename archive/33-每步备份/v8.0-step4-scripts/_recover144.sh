#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo 144 > $P/hi_target 2>/dev/null
sleep 1
echo 0 > $P/hi_enable 2>/dev/null
echo 0 > $S/hi.pref 2>/dev/null
rm -f $S/hi.test 2>/dev/null
echo "hi_target=$(cat $P/hi_target) hi_enable=$(cat $P/hi_enable) link=$(grep -o 'link=[0-9]*' $P/status | head -1) fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1)"
