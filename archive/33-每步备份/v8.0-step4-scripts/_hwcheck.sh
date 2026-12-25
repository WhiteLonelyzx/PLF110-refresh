#!/system/bin/sh
echo "=== 本次开机是否重载过 HWC ==="
grep -c "hwc: 重载" /data/adb/plf110_refresh/sync.log 2>/dev/null
grep "hwc:" /data/adb/plf110_refresh/sync.log 2>/dev/null | tail -n 5
echo "=== 当前状态 ==="
P=/sys/module/plf110_144_mode/parameters
echo "fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1) mode=$(cat $P/mode165)"
