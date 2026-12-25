#!/system/bin/sh
# PLF110 144Hz 模块 —— 9-游戏不接管（MT管理器长按 → 执行）
# 作用：游戏在前台时模块不再接管刷新率，完全交还厂商的游戏场景调度（更省电）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_self.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_self.sh ]; then exec su -c "sh /sdcard/Download/_plf110_self.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
: > "$M/gamepass" 2>/dev/null
if [ -f "$M/gamepass" ]; then
  echo "已设置：游戏里【不接管】，交还厂商调度"
  echo "（想恢复默认的“游戏里也按你选的档位跑”：执行 10-恢复游戏接管.sh）"
else
  echo "设置失败：找不到模块目录 $M（模块是否刷入？）"
fi
