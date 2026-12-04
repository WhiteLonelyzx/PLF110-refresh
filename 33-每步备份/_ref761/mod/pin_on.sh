#!/system/bin/sh
# 开启钉档（模块自带工具；MT管理器长按执行即可）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  cp "$SELF" /sdcard/Download/PLF110-工具/_pin_on.sh 2>/dev/null || cp "$SELF" /sdcard/Download/_pin_on.sh 2>/dev/null
  if [ -f /sdcard/Download/PLF110-工具/_pin_on.sh ]; then exec su -c "sh /sdcard/Download/PLF110-工具/_pin_on.sh"; fi
  if [ -f /sdcard/Download/_pin_on.sh ]; then exec su -c "sh /sdcard/Download/_pin_on.sh"; fi
  exec su -c "sh $SELF"
fi
M=${0%/*}
OUT=/sdcard/Download/PLF110-钉档操作结果.txt
{
  echo "=== 开启钉档 ==="
  : > "$M/pin"
  sh "$M/vendor144.sh" pin
  echo "名单：$(grep -v '^#' "$M/pin_list.txt" | grep -v '^$' | tr '\n' ' ')"
  echo "完成：重启后生效"
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo "结果也写在 $OUT"
