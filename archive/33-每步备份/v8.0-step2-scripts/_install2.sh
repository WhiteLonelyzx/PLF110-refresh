#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
K=$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko
cp /data/local/tmp/ko_v80_step2.ko "$K" && chmod 644 "$K" && chown 0:0 "$K"
md5sum "$K"
