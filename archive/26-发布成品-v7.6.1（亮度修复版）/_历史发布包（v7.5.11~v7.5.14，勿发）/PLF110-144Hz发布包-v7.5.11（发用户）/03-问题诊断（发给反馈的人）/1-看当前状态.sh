#!/system/bin/sh
# PLF110 144Hz 模块 —— 11-看当前状态（MT管理器长按 → 执行）
# 输出：/sdcard/Download/PLF110-当前状态.txt
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_self.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_self.sh ]; then exec su -c "sh /sdcard/Download/_plf110_self.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
OUT=/sdcard/Download/PLF110-当前状态.txt
{
  echo "=== PLF110 当前状态  $(date '+%Y-%m-%d %H:%M:%S') ==="
  echo "模块: $(grep -E '^version=' "$M/module.prop" 2>/dev/null)"
  if [ -f "$M/fight.sh" ]; then sh "$M/fight.sh"; else echo "找不到 $M/fight.sh"; fi
  echo ""
  echo "--- 面板/内核模块 ---"
  grep -o 'active_fps=[0-9-]*' /sys/module/plf110_144_mode/parameters/status 2>/dev/null | head -1
  grep -o 'fps=[0-9,]*' /sys/module/plf110_144_mode/parameters/status 2>/dev/null | head -1
  grep -o 'frame timing:.*' /sys/module/plf110_144_mode/parameters/diag 2>/dev/null | head -1
  echo ""
  echo "--- 游戏相关状态 ---"
  echo "游戏让路标记: $([ -f "$M/gamepass" ] && echo 开 || echo 关)   前台缓存: $(cat /data/adb/plf110_refresh/fg.pkg 2>/dev/null)   游戏态: $(cat /data/adb/plf110_refresh/game.state 2>/dev/null)   让路到: $(cat /data/adb/plf110_refresh/game.yield.until 2>/dev/null)"
  grep -o '<item package="com.tencent.tmgp.pubgmhd"[^>]*>' /data/system/refresh_rate_config.xml 2>/dev/null | tail -2
  echo ""
  echo "--- 两个厂商帧率特性的状态（v7.5.3 深挖）---"
  echo "动效限帧 sys_dynamic_frame_config: $(sh "$M/dynframe.sh" state 2>/dev/null)（default=厂商默认压120 / off=已关）"
  echo "  数据份 /data/oplus/os/sys_dynamic_frame_config.xml: version=$(grep -o '<version>[0-9]*' /data/oplus/os/sys_dynamic_frame_config.xml 2>/dev/null | head -1 | tr -cd '0-9') 总开关=$(grep -o '<enable>[a-z]*' /data/oplus/os/sys_dynamic_frame_config.xml 2>/dev/null | head -1 | tr -cd 'a-z') 温控=$(grep -o '<thermalLimit>[0-9]*' /data/oplus/os/sys_dynamic_frame_config.xml 2>/dev/null | head -1 | tr -cd '0-9')"
  echo "VRR oplus_vrr_config: $(sh "$M/vendor144.sh" vrr-state 2>/dev/null)（default/closed/strong）  data version=$(grep -o '"version": *[0-9]*' /data/system/oplus_vrr_config.json 2>/dev/null | head -1 | tr -cd '0-9')"
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "已输出：/sdcard/Download/PLF110-当前状态.txt"
