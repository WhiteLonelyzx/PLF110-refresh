#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo 0 > $P/hi_vfp
echo 145 > $P/hi_target
sleep 1
echo "target=$(cat $P/hi_target) vfp=$(cat $P/vfp144)"
grep -E "^active table" $P/diag
# 不做 HWC 重载，只重选一次模式
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
