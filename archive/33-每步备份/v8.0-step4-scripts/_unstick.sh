#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
rm -f $S/hi.test
echo 0 > $P/hi_vfp
echo 144 > $P/hi_target
echo "marker=$([ -f $S/hi.test ] && echo yes || echo no) target=$(cat $P/hi_target)"
