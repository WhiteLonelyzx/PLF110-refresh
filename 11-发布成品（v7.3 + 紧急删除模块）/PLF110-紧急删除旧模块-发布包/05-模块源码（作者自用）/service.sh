#!/system/bin/sh
# ===========================================================================
#  PLF110 旧模块清理修复 v1.3 · service 阶段
#    1) 把修复报告复制到 /sdcard（post-fs-data 阶段 sdcard 还没挂载）
#    2) 让本修复包自动移除（标记 remove + 延迟自删，双保险）
# ===========================================================================
sleep 20
MD=/data/adb/modules
MU=/data/adb/modules_update
REP=/data/adb/plf110_repair_report.txt

cp "$REP" /sdcard/PLF110-修复报告.txt 2>/dev/null
[ -f /sdcard/PLF110-修复报告.txt ] || cp "$REP" /data/media/0/PLF110-修复报告.txt 2>/dev/null

touch "$MD/plf110_repair/remove" 2>/dev/null
(
  sleep 30
  rm -rf "$MD/plf110_repair" "$MU/plf110_repair" 2>/dev/null
) &
exit 0
