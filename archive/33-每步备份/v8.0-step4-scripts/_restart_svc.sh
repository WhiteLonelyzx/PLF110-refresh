#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
S=/data/adb/plf110_refresh
PID=$(cat $S/loop.pid 2>/dev/null)
[ -n "$PID" ] && kill "$PID" 2>/dev/null
sleep 1
rm -f $S/loop.pid
cd $M
nohup sh $M/service.sh >/dev/null 2>&1 &
sleep 3
echo "loop.pid=$(cat $S/loop.pid 2>/dev/null)"
tail -n 3 $S/sync.log
