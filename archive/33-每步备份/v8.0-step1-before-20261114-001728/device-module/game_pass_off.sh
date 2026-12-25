#!/system/bin/sh
# PLF110 144Hz 模块 —— 10-恢复游戏接管（MT管理器长按 → 执行）
# 作用：恢复默认行为 —— 游戏在前台时模块也按你选的档位接管（144 档就是 144）
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_self.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_self.sh ]; then exec su -c "sh /sdcard/Download/_plf110_self.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
rm -f "$M/gamepass" 2>/dev/null
if [ -f "$M/gamepass" ]; then
  echo "取消失败：$M/gamepass 还在（权限问题？）"
else
  echo "已恢复默认：游戏里【按你选的档位接管】（144 档就是 144）"
fi
