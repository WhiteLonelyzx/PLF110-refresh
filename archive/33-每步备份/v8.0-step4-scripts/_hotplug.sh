#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "== 先让 145 退出模式表（hi_enable=0）=="
echo 1 > $S/hi.test        # 让服务停手，避免它干预
echo 0 > $P/hi_enable
sleep 8
echo "avail=$(grep -o "avail=[0-9]*" $P/status | head -1)"
echo "SF 模式数=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")"
echo "== 只注入（hotplug），不重载 HWC =="
echo 1 > $P/hi_enable
for i in 1 2 3 4 5 6 7 8 9 10; do
  sleep 1
  N=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -cE "^ +\{id=[0-9]+,")
  A=$(grep -o "avail=[0-9]*" $P/status | head -1)
  echo "  t=${i}s  内核 $A  SF=$N"
  [ "$N" -ge 6 ] && break
done
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -E "vsyncRate=(144|145)\.00" | head -n 4
rm -f $S/hi.test
