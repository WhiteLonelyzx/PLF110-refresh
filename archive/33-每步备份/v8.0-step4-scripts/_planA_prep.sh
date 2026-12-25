#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
# 方案 A：不再注入高频模式，hi_enable 一律 0；表回到 5 条
echo 0 > $S/hi.pref
echo 0 > $P/hi_enable
echo "hi_enable=$(cat $P/hi_enable) hi.pref=$(cat $S/hi.pref)"
echo "avail=$(grep -o 'avail=[0-9]*' $P/status | head -1)"
