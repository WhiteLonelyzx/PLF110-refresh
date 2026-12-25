#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "== 开机态 =="
echo "avail=$(grep -o "avail=[0-9]*" $P/status | head -1)"
echo "SF=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")"
echo "== 停手 + 注入 145 =="
echo 1 > $S/hi.test
echo 1 > $P/hi_enable
for i in 1 2 3 4 5 6 7 8 9 10; do
  sleep 1
  N=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")
  A=$(grep -o "avail=[0-9]*" $P/status | head -1 | cut -d= -f2)
  echo "  t=${i}s 内核=$A SF=$N"
done
rm -f $S/hi.test
