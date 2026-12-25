#!/system/bin/sh
# PLF110 144Hz 模块 —— 13-试165Hz（3分钟内确认）（MT管理器长按 → 执行）
# 只有体质特别好的屏幕才能稳住 165Hz；花屏/闪烁属于正常失败，等 3 分钟自动回 144。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_hr.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_hr.sh ]; then exec su -c "sh /sdcard/Download/_plf110_hr.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
sh "$M/highrate.sh" 165
