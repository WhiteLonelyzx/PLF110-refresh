#!/system/bin/sh
S=/data/adb/plf110_refresh
echo 0 > $S/hi.pref
settings put system peak_refresh_rate 144
settings delete system min_refresh_rate 2>/dev/null
echo "hi.pref=$(cat $S/hi.pref) peak=$(settings get system peak_refresh_rate)"
