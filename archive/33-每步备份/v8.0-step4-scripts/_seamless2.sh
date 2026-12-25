#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "== 开机态 =="
echo "avail=$(grep -o "avail=[0-9]*" $P/status | head -1)"
echo "hi_enable=$(grep -o "hi_enable=[0-9]*" $P/status | head -1)"
echo "fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1)"
echo "SF 模式数=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")"
dmesg | grep -c "plf110_144_mode" >/dev/null 2>&1
echo "== 切 145（不重载）=="
T0=$(date +%s)
settings put secure plf110_high_rate 145
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  sleep 1
  F=$(grep -o "active_fps=[0-9-]*" $P/status | head -1 | cut -d= -f2)
  [ "$F" = "145" ] && break
done
echo "耗时约 $(( $(date +%s) - T0 ))s  fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
echo "== 切回 144（不重载）=="
settings put secure plf110_high_rate 144
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  sleep 1
  F=$(grep -o "active_fps=[0-9-]*" $P/status | head -1 | cut -d= -f2)
  [ "$F" = "144" ] && break
done
echo "fps=$(grep -o "active_fps=[0-9-]*" $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
tail -n 6 /data/adb/plf110_refresh/sync.log
