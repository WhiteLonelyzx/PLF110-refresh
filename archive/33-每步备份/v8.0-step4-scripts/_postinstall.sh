#!/system/bin/sh
S=/data/adb/plf110_refresh
echo "== install.log 尾 =="
tail -n 8 $S/install.log 2>/dev/null || echo "(无 install.log)"
echo "== backup =="
ls -l $S/backup 2>/dev/null | head -n 6
echo "build.id in backup: $(cat $S/backup/build.id 2>/dev/null || echo 无)"
echo "version in backup: $(cat $S/backup/version 2>/dev/null || echo 无)"
echo "manifest 行数: $(wc -l < $S/backup/manifest.md5 2>/dev/null || echo 0)"
echo "== modules_update =="
[ -f /data/adb/modules_update/plf110_refresh/module.prop ] && grep -E "^(version|versionCode)=" /data/adb/modules_update/plf110_refresh/module.prop || echo "(modules_update 无)"
cat /data/adb/modules_update/plf110_refresh/build.id 2>/dev/null
