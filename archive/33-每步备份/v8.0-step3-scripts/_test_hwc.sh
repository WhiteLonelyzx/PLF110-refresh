#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
sfmodes() {
  echo "  [SF] $(dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,') modes"
  dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -E '^ +\{id=[0-9]+,' | sed -n 's/.*{id=\([0-9]*\).*vsyncRate=\([0-9.]*\) Hz.*/    id \1 -> \2/p'
}
echo '### 1) 开 hi'
echo 1 > $P/hi_enable
sleep 8
grep -o 'avail=[0-9]*' $P/status | head -1
grep -E '^hi modes:' $P/diag
sfmodes
echo '### 2) 手动重载 HWC（setprop ctl.restart vendor.hwcomposer-3-2）'
setprop ctl.restart vendor.hwcomposer-3-2
sleep 6
getprop init.svc.vendor.hwcomposer-3-2
sfmodes
grep -o 'active_fps=[0-9-]*' $P/status | head -1
echo '### 3) 重新选 144'
sh $M/setrate.sh 4
sleep 4
grep -o 'active_fps=[0-9-]*' $P/status | head -1
grep -o 'hopping=[0-9]*' $P/status | head -1
sfmodes
