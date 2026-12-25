#!/system/bin/sh
# v8.0 第 3 步装机：service.sh + post-fs-data.sh + module.prop + 审查修复后的 ko（262,040 B / F7A653CC）
M=/data/adb/modules/plf110_refresh
cp /data/local/tmp/v80s3_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
cp /data/local/tmp/v80s3_postfs.sh "$M/post-fs-data.sh" && chmod 755 "$M/post-fs-data.sh" && chown 0:0 "$M/post-fs-data.sh"
cp /data/local/tmp/v80s3_module.prop "$M/module.prop" && chmod 644 "$M/module.prop" && chown 0:0 "$M/module.prop"
# v8.0 第 3 步同时带上代码审查后的 ko（2075/F7A6 系列，144 行为不变）
cp /data/local/tmp/ko_v80_step3.ko "$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko" && chmod 644 "$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko"
sh -n "$M/service.sh" && echo service_syntax_ok
sh -n "$M/post-fs-data.sh" && echo postfs_syntax_ok
md5sum "$M/service.sh" "$M/post-fs-data.sh" "$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko"
grep -E "^version" "$M/module.prop"
echo "装完请重启：adb reboot"
