#!/system/bin/sh
set -e
M=/data/adb/modules/plf110_refresh
cd "$M" || exit 1
tar xzf /data/local/tmp/pub803.tar.gz
chmod 755 "$M"/*.sh 2>/dev/null
rm -f "$M/../plf110_refresh/.seamless" 2>/dev/null
echo "service md5= $(md5sum "$M/service.sh" | cut -d" " -f1)"
echo "ko md5= $(md5sum "$M/ko/6.1.157-android14-11-o-ga05da223fb30/PLF110_144_Mode.ko" | cut -d" " -f1)"
grep -E "^version" "$M/module.prop"
