#!/system/bin/sh
# v8.0 第 4 步装机：ko + service.sh + hitier.sh + module.prop（装完重启一次）
M=/data/adb/modules/plf110_refresh
K=$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko
cp /data/local/tmp/v80s4_ko.ko "$K" && chmod 644 "$K" && chown 0:0 "$K"
cp /data/local/tmp/v80s4_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
cp /data/local/tmp/v80s4_hitier.sh "$M/hitier.sh" && chmod 755 "$M/hitier.sh" && chown 0:0 "$M/hitier.sh"
# 第 3 步：post-fs-data 在 insmod 时带上 hi_enable（开机就位）
cp /data/local/tmp/v80s4_postfs.sh "$M/post-fs-data.sh" && chmod 755 "$M/post-fs-data.sh" && chown 0:0 "$M/post-fs-data.sh"
cp /data/local/tmp/v80s4_module.prop "$M/module.prop" && chmod 644 "$M/module.prop" && chown 0:0 "$M/module.prop"
sh -n "$M/service.sh" && echo service_syntax_ok
sh -n "$M/hitier.sh" && echo hitier_syntax_ok
sh -n "$M/post-fs-data.sh" && echo postfs_syntax_ok
md5sum "$K" "$M/service.sh" "$M/hitier.sh"
grep -E "^version" "$M/module.prop"
test -e /data/adb/plf110_refresh/hi.test && rm -f /data/adb/plf110_refresh/hi.test
echo "装完请重启：adb reboot"
