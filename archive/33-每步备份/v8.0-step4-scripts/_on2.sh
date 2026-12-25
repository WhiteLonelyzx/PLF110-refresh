#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
: > $S/hi.test
echo 1 > $S/hi.pref
echo 1 > $P/hi_enable
echo "hi_enable=$(cat $P/hi_enable) marker=$([ -f $S/hi.test ] && echo yes || echo no)"
