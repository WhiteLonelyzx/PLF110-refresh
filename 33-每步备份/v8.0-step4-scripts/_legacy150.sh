#!/system/bin/sh
# 复现 11-07 老路径：mode165=150（含 patch_all_slots 粘性链路）+ 强制重选
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
rm -f $S/hi.test
echo "before: fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) target=$(cat $P/hi_target) link=$(grep -o 'link=[0-9]*' $P/status | head -1)"
echo 150 > $P/mode165
sleep 2
echo "after mode165=150: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
echo "final: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
sed -n "/^connector modes:/,/^trace:/p" $P/diag | grep "^  \[1\]"
