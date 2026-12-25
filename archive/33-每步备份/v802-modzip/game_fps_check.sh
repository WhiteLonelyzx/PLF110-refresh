#!/system/bin/sh
# 游戏帧率核对 —— 给 MT管理器 直接运行（不用手打命令）
# 输出：/sdcard/Download/PLF110-游戏帧率核对.txt
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_fps.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_fps.sh ]; then exec su -c "sh /sdcard/Download/_plf110_fps.sh"; fi
  exec su -c "sh $SELF"
fi
S=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
OUT=/sdcard/Download/PLF110-游戏帧率核对.txt
{
  echo "=== PLF110 游戏帧率核对 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')   内核: $(uname -r)"
  echo "模块: $(grep -E '^version=' $M/module.prop 2>/dev/null)   档位: $(settings get secure oplus_customize_screen_refresh_rate)"
  echo "peak=$(settings get system peak_refresh_rate)  min=$(settings get system min_refresh_rate)"
  echo ""
  echo "--- 每 2 秒一行（保持游戏在前台）：面板真实帧率 / DSI链路 / 渲染上限 / 前台应用 ---"
  i=0
  while [ $i -lt 15 ]; do
    FPS=$(grep -o 'active_fps=[0-9-]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    LINK=$(grep -o 'link=[0-9]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    HOP=$(grep -o 'hopping=[0-9-]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    RF=$(dumpsys display 2>/dev/null | grep -o 'renderFrameRate [0-9.]*' | head -1 | awk '{print $2}')
    PKG=$(dumpsys activity activities 2>/dev/null | grep -m1 topResumedActivity | sed -n 's/.*[uU]0 \([^/]*\)\/.*/\1/p')
    [ -z "$PKG" ] && PKG="?"
    echo "  $(date '+%H:%M:%S')  panel=$FPS  dsi=$LINK  hop=$HOP  render=$RF  app=$PKG"
    i=$((i+1)); sleep 2
  done
  echo ""
  echo "--- 怎么读 ---"
  echo "  panel= 是显示驱动报出的真实面板帧率（144 就是真 144，dsi=1394 是真链路速率）；"
  echo "  游戏里显示的数字是游戏自己统计的实际出帧，通常比面板低 1~3 帧，141~144 都正常；"
  echo "  一直掉到 120/60 才是有东西在抢档。"
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "已输出：/sdcard/Download/PLF110-游戏帧率核对.txt   <- 把这个发我"
