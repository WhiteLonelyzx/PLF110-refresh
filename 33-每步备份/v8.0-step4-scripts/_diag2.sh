#!/system/bin/sh
S=/data/adb/plf110_refresh
echo "fight.count=$(cat $S/fight.count 2>/dev/null) fight.last=$(cat $S/fight.last 2>/dev/null)"
echo "now=$(date +%s)"
echo "=== sync.log 尾 20 ==="
tail -n 20 $S/sync.log
