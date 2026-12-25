#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
cp /data/local/tmp/v80s3d_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
sh -n "$M/service.sh" && echo service_syntax_ok
md5sum "$M/service.sh"
