#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
ls $P >/dev/null 2>&1 || { echo "module not loaded"; exit 1; }
echo 1 > $P/hi_enable
echo "hi_enable=$(cat $P/hi_enable)"
