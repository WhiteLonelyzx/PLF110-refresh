#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "=== sync.log 尾 ==="
tail -n 10 /data/adb/plf110_refresh/sync.log 2>/dev/null
echo "=== 状态 ==="
echo "fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
echo "verified=$(grep -o 'verified=[0-9]*' $P/status | head -1)"
echo "loop.pid=$(cat /data/adb/plf110_refresh/loop.pid 2>/dev/null)"
ps -A 2>/dev/null | grep -c service.sh
