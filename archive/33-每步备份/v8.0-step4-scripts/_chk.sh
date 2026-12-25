#!/system/bin/sh
tail -n 12 /data/adb/plf110_refresh/sync.log
echo "--- fight ---"
cat /data/adb/plf110_refresh/fight.count 2>/dev/null; echo
