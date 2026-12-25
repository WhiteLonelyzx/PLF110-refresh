#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
O=/data/local/tmp/watch.out
: > $O
echo "start $(date +%T) fps=$(grep -o "active_fps=[0-9-]*" $P/status)" >> $O
i=0
prev=""
while [ $i -lt 90 ]; do
  sleep 1
  i=$((i+1))
  F=$(grep -o "active_fps=[0-9-]*" $P/status | cut -d= -f2)
  if [ "$F" != "$prev" ]; then echo "$(date +%T) ${i}s fps=$F" >> $O; prev="$F"; fi
done
echo "status: $(grep -o "active_fps=[0-9-]*\|link=[0-9]*\|hopping=[0-9]*" $P/status | tr "\n" " ")" >> $O
echo "sf: $(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode)" >> $O
echo "high=$(settings get secure plf110_high_rate) applied=$(settings get secure plf110_high_applied) state=$(settings get secure plf110_high_state)" >> $O
tail -n 8 /data/adb/plf110_refresh/sync.log >> $O
