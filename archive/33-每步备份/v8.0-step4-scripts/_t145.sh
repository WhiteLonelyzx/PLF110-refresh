#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "before: $(grep -o "active_fps=[0-9-]*" $P/status) $(grep -o "link=[0-9]*" $P/status)"
T0=$(date +%s)
settings put secure plf110_high_rate 145
settings put secure oplus_customize_screen_refresh_rate 4
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18; do
  sleep 1
  F=$(grep -o "active_fps=[0-9-]*" $P/status | cut -d= -f2)
  [ "$F" = "145" ] && break
done
echo "耗时: $(( $(date +%s) - T0 ))s"
echo "after: $(grep -o "active_fps=[0-9-]*" $P/status) $(grep -o "link=[0-9]*" $P/status) $(grep -o "hopping=[0-9]*" $P/status)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
cat /proc/mtkfb 2>/dev/null | grep -i -m1 fps
echo "--- log ---"
tail -n 5 $S/sync.log
