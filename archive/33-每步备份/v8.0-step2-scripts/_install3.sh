#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
cp /data/local/tmp/v80_service.sh "$M/service.sh" && chmod 755 "$M/service.sh" && chown 0:0 "$M/service.sh"
cp /data/local/tmp/v80_setrate.sh "$M/setrate.sh" && chmod 755 "$M/setrate.sh" && chown 0:0 "$M/setrate.sh"
md5sum "$M/service.sh" "$M/setrate.sh"
sh -n "$M/service.sh" && echo service_syntax_ok
sh -n "$M/setrate.sh" && echo setrate_syntax_ok
