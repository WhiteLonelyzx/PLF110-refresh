#!/system/bin/sh
# PLF110 144Hz 模块 —— 16-关掉动效限帧（动画时不掉到 120）（MT管理器长按 → 执行）
# 关掉厂商「动画/滑动/输入法/弹窗时把目标帧率压到 120」的特性；144/165 档下动画不再掉档。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_df.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_df.sh ]; then exec su -c "sh /sdcard/Download/_plf110_df.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
: > "$M/dynframe" 2>/dev/null
sh "$M/dynframe.sh" apply
echo ""
echo "（开机也会自动保持；想恢复：长按执行 17-恢复动效限帧.sh）"
