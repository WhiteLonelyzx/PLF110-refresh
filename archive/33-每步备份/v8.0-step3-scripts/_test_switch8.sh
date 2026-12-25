#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
act() {
  echo "  active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1 | cut -d= -f2)  link=$(grep -o 'link=[0-9]*' $P/status | head -1 | cut -d= -f2)  hop=$(grep -o 'hopping=[0-9]*' $P/status | head -1 | cut -d= -f2)"
  dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 'activeMode=' | sed -n 's/.*activeMode={id=\([0-9]*\).*vsyncRate=\([0-9.]*\) Hz.*/  SF activeMode id \1 -> \2 Hz/p'
}
echo '### 当前'
act
echo '### setrate 3 (120Hz)'
sh $M/setrate.sh 3
sleep 4
act
echo '### setrate 4 (144Hz)'
sh $M/setrate.sh 4
sleep 4
act
