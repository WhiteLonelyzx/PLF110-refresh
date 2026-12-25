#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
: > $S/hi.test
sleep 2
echo 27 > $P/hi_vfp
echo 150 > $P/hi_target
sleep 1
echo "vfp=$(cat $P/hi_vfp) target=$(cat $P/hi_target) mode1=$(sed -n '/^connector modes:/,/^trace:/p' $P/diag | grep '^  \[1\]')"
grep -E "^active table" $P/diag
setprop ctl.restart vendor.hwcomposer-3-2
