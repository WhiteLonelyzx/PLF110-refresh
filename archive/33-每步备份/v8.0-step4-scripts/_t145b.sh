#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
O=/data/local/tmp/t145.out
: > $O
echo "start $(date +%T)" >> $O
settings put secure plf110_high_rate 145
settings put secure oplus_customize_screen_refresh_rate 4
i=0
while [ $i -lt 30 ]; do
  sleep 1
  i=$((i+1))
  F=$(grep -o "active_fps=[0-9-]*" $P/status | cut -d= -f2)
  [ "$F" = "145" ] && { echo "reached145_after=${i}s" >> $O; break; }
done
echo "status: $(grep -o "active_fps=[0-9-]*\|link=[0-9]*\|hopping=[0-9]*" $P/status | tr "\n" " ")" >> $O
echo "sf: $(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode)" >> $O
echo "panel: $(cat /proc/mtkfb 2>/dev/null | grep -i -m1 fps)" >> $O
tail -n 6 /data/adb/plf110_refresh/sync.log >> $O
echo "done" >> $O
