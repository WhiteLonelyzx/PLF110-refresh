#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
settings put secure plf110_high_rate 145
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  sleep 1
  F=$(grep -o "active_fps=[0-9-]*" $P/status | head -1 | cut -d= -f2)
  [ "$F" = "145" ] && break
done
echo "fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1)  link=$(grep -o "link=[0-9]*" $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
tail -n 4 /data/adb/plf110_refresh/sync.log
