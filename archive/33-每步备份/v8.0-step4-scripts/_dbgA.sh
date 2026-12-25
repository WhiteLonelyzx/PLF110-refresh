#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "hi_enable=$(cat $P/hi_enable)  hi_target=$(cat $P/hi_target 2>/dev/null)"
echo "avail=$(grep -o 'avail=[0-9]*' $P/status | head -1)"
echo "active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1)"
echo "link=$(grep -o 'link=[0-9]*' $P/status | head -1) hop=$(grep -o 'hopping=[0-9]*' $P/status | head -1)"
echo "--- connector modes ---"
sed -n "/^connector modes:/,/^trace:/p" $P/diag | grep "^  \["
echo "--- 切档报错 ---"
dmesg | grep -E "not support dst mode|hi_target" | tail -n 6
