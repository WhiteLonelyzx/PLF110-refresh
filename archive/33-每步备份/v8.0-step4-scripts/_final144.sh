#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
rm -f $S/hi.test
echo 0 > $P/hi_vfp
echo 144 > $P/hi_target
sleep 1
setprop ctl.restart vendor.hwcomposer-3-2
sleep 10
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
head -n 3 /proc/mtkfb | tail -n 1
