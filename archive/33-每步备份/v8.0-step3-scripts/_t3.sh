#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
L=/data/local/tmp/t3.log
: > $L
sfn() {
  dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,'
}
snap() {
  echo "$(date '+%H:%M:%S') [$1] hi=$(cat $P/hi_enable) avail=$(grep -o 'avail=[0-9]*' $P/status|head -1|cut -d= -f2) fps=$(grep -o 'active_fps=[0-9-]*' $P/status|head -1|cut -d= -f2) link=$(grep -o 'link=[0-9]*' $P/status|head -1|cut -d= -f2) SF=$(sfn)" >> $L
}
snap start
echo "$(date '+%H:%M:%S') === echo 1 ===" >> $L
echo 1 > $P/hi_enable
i=0
while [ $i -lt 8 ]; do sleep 3; i=$((i+1)); snap "hi=1 +$((i*3))s"; done
echo "$(date '+%H:%M:%S') === setrate 4 ===" >> $L
sh /data/adb/modules/plf110_refresh/setrate.sh 4 >/dev/null 2>&1
i=0
while [ $i -lt 3 ]; do sleep 3; i=$((i+1)); snap "setrate4 +$((i*3))s"; done
echo "$(date '+%H:%M:%S') === echo 0 ===" >> $L
echo 0 > $P/hi_enable
i=0
while [ $i -lt 6 ]; do sleep 3; i=$((i+1)); snap "hi=0 +$((i*3))s"; done
echo "$(date '+%H:%M:%S') DONE" >> $L
