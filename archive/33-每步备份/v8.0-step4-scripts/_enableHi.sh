#!/system/bin/sh
S=/data/adb/plf110_refresh
echo 1 > $S/hi.pref
echo "hi.pref=$(cat $S/hi.pref)"
