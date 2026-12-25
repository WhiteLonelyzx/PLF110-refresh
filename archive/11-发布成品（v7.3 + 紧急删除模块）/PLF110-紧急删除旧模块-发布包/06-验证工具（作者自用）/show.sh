#!/system/bin/sh
# 设备端辅助：列出模块 + 打印修复报告（避免 adb 命令行出现中文）
MD=/data/adb/modules
echo "### 模块目录"
for d in "$MD"/*/; do
  [ -d "$d" ] || continue
  id=$(basename "$d")
  b=$(od -An -tu1 -N3 "$d/module.prop" 2>/dev/null | awk '{print $1" "$2" "$3}')
  cr=0
  [ -f "$d/module.prop" ] && cr=$(tr -d "\r" < "$d/module.prop" | wc -c)
  echo "  $id"
done
echo "### 目标目录状态"
for id in plf110_144 plf110_144_unlock plf110_repair plf110_refresh; do
  if [ -d "$MD/$id" ]; then echo "  EXISTS   $id"; else echo "  GONE     $id"; fi
done
echo "### 修复报告"
for f in /sdcard/PLF110-修复报告.txt /data/media/0/PLF110-修复报告.txt /data/adb/plf110_repair_report.txt; do
  if [ -f "$f" ]; then
    echo "  --- $f ---"
    cat "$f"
    break
  fi
done
echo "### 模块状态（若 v7.3 在运行）"
cat /sys/module/plf110_144_mode/parameters/status 2>/dev/null || echo "  (无 144Hz 模块)"
echo "### 内核里加载的模块"
grep -c plf110 /proc/modules 2>/dev/null
