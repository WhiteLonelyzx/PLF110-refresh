#!/system/bin/sh
# 关闭钉档（模块自带工具；MT管理器长按执行即可）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  cp "$SELF" /sdcard/Download/PLF110-工具/_pin_off.sh 2>/dev/null || cp "$SELF" /sdcard/Download/_pin_off.sh 2>/dev/null
  if [ -f /sdcard/Download/PLF110-工具/_pin_off.sh ]; then exec su -c "sh /sdcard/Download/PLF110-工具/_pin_off.sh"; fi
  if [ -f /sdcard/Download/_pin_off.sh ]; then exec su -c "sh /sdcard/Download/_pin_off.sh"; fi
  exec su -c "sh $SELF"
fi
M=${0%/*}
rm -f "$M/pin"
sh "$M/vendor144.sh" pin-off
rm -f /data/adb/plf110_refresh/pin.rate
echo "已关闭钉档：重启后生效"
