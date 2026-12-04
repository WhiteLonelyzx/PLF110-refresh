#!/system/bin/sh
# 只放测试标记（让同步循环停手），不碰 hi_enable（方案 A 不需要高频模式）
S=/data/adb/plf110_refresh
: > $S/hi.test
echo "marker=$([ -f $S/hi.test ] && echo yes) hi_enable=$(cat /sys/module/plf110_144_mode/parameters/hi_enable)"
