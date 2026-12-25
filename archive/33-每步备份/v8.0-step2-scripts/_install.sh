#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
K=$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko
cp /data/local/tmp/ko_v80_step2.ko "$K" && chmod 644 "$K" && chown 0:0 "$K"
cp /data/local/tmp/v80_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
cp /data/local/tmp/v80_setrate.sh "$M/setrate.sh" && chmod 755 "$M/setrate.sh" && chown 0:0 "$M/setrate.sh"
md5sum "$K" "$M/service.sh" "$M/setrate.sh"
ls -l "$K" "$M/service.sh" "$M/setrate.sh"
