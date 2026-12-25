#!/system/bin/sh
S=/data/adb/plf110_refresh
P=/sys/module/plf110_144_mode/parameters
rm -f $S/hi.test
echo 1 > $S/hi.pref
settings put secure plf110_caps_145 1
echo "hi.pref=$(cat $S/hi.pref)"
