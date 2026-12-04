#!/system/bin/sh
# _retime_hwc.sh <rate> : 就地重定时 + 让框架重新枚举（HWC 重载）
T="$1"
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
: > $S/hi.test
sleep 4
echo "$T" > $P/hi_target || { echo "WRITE FAILED"; exit 1; }
sleep 1
echo "retimed: target=$(cat $P/hi_target) fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) link=$(grep -o 'link=[0-9]*' $P/status | head -1)"
echo "mode[1]: $(sed -n '/^connector modes:/,/^trace:/p' $P/diag | grep '^  \[1\]')"
setprop ctl.restart vendor.hwcomposer-3-2
echo "hwc restarted"
