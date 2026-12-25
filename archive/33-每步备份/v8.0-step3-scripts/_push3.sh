#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
cp /data/local/tmp/v80s3c_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
sh -n "$M/service.sh" && echo service_syntax_ok
rm -f /data/adb/plf110_refresh/hi.enable.prev
md5sum "$M/service.sh"
