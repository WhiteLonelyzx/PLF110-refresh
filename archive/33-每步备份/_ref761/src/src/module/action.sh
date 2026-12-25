#!/system/bin/sh
# 「执行」按钮：在【只读模式】与【正常模式】之间切换（重启后生效）
#   只读模式：只做识别与校验，一个显示参数都不写（绝不会黑屏）
#   正常模式：144Hz 档位生效
MODDIR=${0%/*}
STATE=/data/adb/plf110_refresh
mkdir -p "$STATE" 2>/dev/null

if [ -f "$MODDIR/first_boot" ]; then
  rm -f "$MODDIR/first_boot" "$STATE/inert" 2>/dev/null
  echo "已放开为【正常模式】—— 重启后 144Hz 生效"
elif [ -f "$STATE/inert" ]; then
  rm -f "$STATE/inert" 2>/dev/null
  echo "已切回【正常模式】—— 重启后生效"
else
  : > "$STATE/inert" 2>/dev/null
  echo "已切为【只读模式】（只识别、不写任何显示参数）—— 重启后生效"
fi