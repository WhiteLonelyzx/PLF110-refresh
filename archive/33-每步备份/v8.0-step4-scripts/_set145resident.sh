#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo 1 > $S/hi.pref
echo 1 > $P/hi_enable
settings put secure plf110_caps_145 1
sleep 6
echo "hi_enable=$(cat $P/hi_enable) hi.pref=$(cat $S/hi.pref) avail=$(grep -o 'avail=[0-9]*' $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -E "vsyncRate=(144|145)\.00" | head -n 4
