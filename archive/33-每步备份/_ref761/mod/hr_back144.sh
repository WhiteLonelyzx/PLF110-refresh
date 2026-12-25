#!/system/bin/sh
# PLF110 144Hz 模块 —— 15-回到144Hz（安全档）（MT管理器长按 → 执行）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_hr.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_hr.sh ]; then exec su -c "sh /sdcard/Download/_plf110_hr.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
ST=/data/adb/plf110_refresh
S=/sys/module/plf110_144_mode/parameters
if [ -w "$S/mode165" ]; then echo 0 > "$S/mode165" 2>/dev/null; fi
rm -f "$M/use165" "$ST/highrate.trial" 2>/dev/null
sleep 2
echo "已回到 144Hz（安全档）：$(grep -o 'active_fps=[0-9]*' "$S/status" 2>/dev/null | head -1)"
