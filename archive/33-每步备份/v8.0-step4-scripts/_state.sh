#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "version=$(grep version= /data/adb/modules/plf110_refresh/module.prop | head -1)"
echo "hi_enable=$(cat $P/hi_enable) hi_vfp=$(cat $P/hi_vfp) hi_target=$(cat $P/hi_target) ext_get_hook=$(cat $P/ext_get_hook)"
echo "hi.pref=$(cat $S/hi.pref 2>/dev/null) marker=$([ -f $S/hi.test ] && echo yes || echo no)"
echo "active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1)"
echo "$(grep -o 'hopping=[0-9]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
grep -E "^active table" $P/diag
grep -E "^connector modes" -A 6 $P/diag | grep "^  \["
