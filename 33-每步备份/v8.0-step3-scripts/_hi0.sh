#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo 0 > $P/hi_enable
echo "hi_enable=$(cat $P/hi_enable)"
