#!/system/bin/sh
# PLF110 144Hz 模块 —— 17-恢复动效限帧（还原厂商默认）（MT管理器长按 → 执行）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_df.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_df.sh ]; then exec su -c "sh /sdcard/Download/_plf110_df.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
rm -f "$M/dynframe" 2>/dev/null
sh "$M/dynframe.sh" revert
