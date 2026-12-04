#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "== 版本 =="
grep -E "^(version|versionCode)=" /data/adb/modules/plf110_refresh/module.prop
md5sum /data/adb/modules/plf110_refresh/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko
echo "== 参数 =="
echo "hi_enable=$(cat $P/hi_enable) hi_vfp=$(cat $P/hi_vfp) hi_target=$(cat $P/hi_target) ext_get_hook=$(cat $P/ext_get_hook)"
echo "== 运行态 =="
echo "fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
grep -E "^active table" $P/diag
head -n 3 /proc/mtkfb | tail -n 1
