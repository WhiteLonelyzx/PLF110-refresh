#!/system/bin/sh
# 终检 + 清理（中文只出现在脚本内部，命令行保持 ASCII）
rm -f /data/adb/show.sh /data/adb/plf110_repair_report.txt
rm -f "/sdcard/PLF110-修复报告.txt" "/data/media/0/PLF110-修复报告.txt"
rm -rf /sdcard/_pull
echo "--- 1) 目标模块是否已清除 ---"
for d in plf110_144 plf110_144_unlock plf110_repair; do
  if [ -d "/data/adb/modules/$d" ]; then echo "  EXISTS $d"; else echo "  CLEAN  $d"; fi
done
echo "--- 2) v7.3 运行状态 ---"
grep -o "verified=[01]" /sys/module/plf110_144_mode/parameters/status
grep -o "panel=[a-z0-9_]*" /sys/module/plf110_144_mode/parameters/status
grep -o "active_fps=[0-9]*" /sys/module/plf110_144_mode/parameters/status
grep -o "hopping=[0-9]*" /sys/module/plf110_144_mode/parameters/status
echo "--- 3) 残留文件检查 ---"
for f in /data/adb/show.sh /data/adb/plf110_repair_report.txt "/sdcard/PLF110-修复报告.txt"; do
  if [ -e "$f" ]; then echo "  EXISTS $f"; else echo "  CLEAN  $f"; fi
done
echo "--- 4) 模块总数 ---"
ls /data/adb/modules | wc -l
rm -f "$0"
