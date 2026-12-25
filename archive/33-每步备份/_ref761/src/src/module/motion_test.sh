#!/system/bin/sh
# 动 / 静 对比测试 —— MT管理器直接运行（不用打命令）
# 目的：确认“掉到 60”是不是因为【画面静止后系统自己降频】（厂商的 ADFR 自适应刷新）
# 用法：跑之前先切到桌面；脚本开始后 前 10 秒 请一直滑动屏幕，后 10 秒 请完全别碰屏幕。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  cp "$SELF" /sdcard/Download/_plf110_switch.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_switch.sh ]; then exec su -c "sh /sdcard/Download/_plf110_switch.sh"; fi
  exec su -c "sh $SELF"
fi
S=/sys/module/plf110_144_mode/parameters
F=/data/system/refresh_rate_config.xml
OUT=/sdcard/Download/PLF110-动静对比.txt
{
  echo "=== PLF110 动/静对比 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')  内核: $(uname -r)"
  echo "配置 defaultRateId=$(grep -o 'defaultRateId=\"[0-9-]*\"' $F 2>/dev/null | head -1)  钉档条目=$(grep -c 'rateId=\"4-4-4-4\"' $F 2>/dev/null)"
  echo ""
  echo "--- 前 10 秒：请【持续滑动屏幕】---"
  i=0
  while [ $i -lt 5 ]; do
    echo "   动 $(date '+%H:%M:%S')  panel=$(grep -o 'active_fps=[0-9-]*' $S/status | head -1 | cut -d= -f2)  hop=$(grep -o 'hopping=[0-9-]*' $S/status | head -1 | cut -d= -f2)"
    i=$((i+1)); sleep 2
  done
  echo ""
  echo "--- 后 10 秒：请【完全不要碰屏幕】---"
  i=0
  while [ $i -lt 5 ]; do
    echo "   静 $(date '+%H:%M:%S')  panel=$(grep -o 'active_fps=[0-9-]*' $S/status | head -1 | cut -d= -f2)  hop=$(grep -o 'hopping=[0-9-]*' $S/status | head -1 | cut -d= -f2)"
    i=$((i+1)); sleep 2
  done
  echo ""
  echo "--- 厂商自适应刷新(ADFR)相关开关的当前值（只读，不改）---"
  for k in disable_adfr_director adfr_factory_mode adfr_policy_change adfr_screen_refresh_rate adfr_close_auto_brightness adfr_enable; do
    for ns in system secure global; do
      v=$(/system/bin/settings get $ns $k 2>/dev/null)
      case "$v" in ''|null|*Failure*) ;; *) echo "   $ns/$k = $v" ;; esac
    done
  done
  echo "--- 相关属性 ---"
  getprop 2>/dev/null | grep -i adfr | head -10
  echo "--- 相关 sysfs（有就显示）---"
  for p in /sys/class/drm/card0-sde-crtc-0/adfr* /sys/kernel/oplus_display/*adfr* /sys/devices/platform/oplus_display/*adfr*; do
    [ -e "$p" ] && echo "   $p = $(cat $p 2>/dev/null)"
  done
  echo ""
  echo "--- 怎么看 ---"
  echo "  动=144、静=60  -> 是厂商的“画面静止自动降频”(ADFR/空闲降频)，不是抢档；144 只在有画面变化时保持。"
  echo "  动/静都=144     -> 台机器没有这个降频，那 60 就是别的原因，把报告和 locate 一起发我。"
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "已输出：/sdcard/Download/PLF110-动静对比.txt   <- 把这个发我"
