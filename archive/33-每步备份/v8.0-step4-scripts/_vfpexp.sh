#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "vfp now = $(cat $P/vfp144)"
echo 27 > $P/vfp144
sleep 1
echo "vfp set = $(cat $P/vfp144)"
# 重新选一次模式，让 param_set 把新表用上
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 8
echo "fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) link=$(grep -o 'link=[0-9]*' $P/status | head -1)"
grep -E "^frame timing" $P/diag
grep -E "^active table" $P/diag
