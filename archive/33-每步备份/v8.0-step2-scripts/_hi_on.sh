#!/system/bin/sh
echo 1 > /sys/module/plf110_144_mode/parameters/hi_enable
echo "hi_enable=$(cat /sys/module/plf110_144_mode/parameters/hi_enable)"
