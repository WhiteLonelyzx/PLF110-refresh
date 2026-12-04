#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "before: fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1) mode165=$(cat $P/mode165) high=$(settings get secure plf110_high_rate)"
settings put secure plf110_high_rate 145
for i in $(seq 1 15); do
  sleep 1
  F=$(grep -o "active_fps=[0-9-]*" $P/status | head -1 | cut -d= -f2)
  [ "$F" = "145" ] && break
done
echo "after:  fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1) link=$(grep -o "link=[0-9]*" $P/status | head -1) mode165=$(cat $P/mode165)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
echo "--- log ---"
tail -n 5 /data/adb/plf110_refresh/sync.log
