#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
: > $S/hi.test
sleep 2
echo 0 > $P/hi_vfp
echo 145 > $P/hi_target
sleep 1
echo "target=$(cat $P/hi_target) vfp=$(cat $P/vfp144)"
grep -E "^active table" $P/diag
setprop ctl.restart vendor.hwcomposer-3-2
sleep 10
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
