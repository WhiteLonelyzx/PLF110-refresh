#!/system/bin/sh
# PLF110 144Hz 模块 —— 12-试150Hz（先试这个）（MT管理器长按 → 执行）
# 150Hz 是 144 与 165 之间的过渡档，用来判断屏幕到底能撑到哪里。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_hr.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_hr.sh ]; then exec su -c "sh /sdcard/Download/_plf110_hr.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
sh "$M/highrate.sh" 150
