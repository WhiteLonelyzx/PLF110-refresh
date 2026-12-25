#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
: > $S/hi.test
sleep 4
echo "marker set; before: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
echo 150 > $P/mode165
sleep 2
echo "after mode165: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
sed -n "/^connector modes:/,/^trace:/p" $P/diag | grep "^  \[1\]"
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
echo "final: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
sed -n "/^connector modes:/,/^trace:/p" $P/diag | grep "^  \[1\]"
dmesg | grep -E "high rate|mode165|hi_target" | tail -n 4
