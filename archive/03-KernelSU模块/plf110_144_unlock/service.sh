#!/system/bin/sh
# PLF110 刷新率控制模块 v6.3
# 作用：把【设置 > 显示与亮度 > 屏幕刷新率】里选的档位（LSPosed 模块画的 60/90/120/144 四行）
#      真正落到面板；读取的键仍是 ColorOS 自己的 oplus_customize_screen_refresh_rate
#      (0=智能切换(本机按120处理) 1=90 2=60 3=120 4=144)。
# v6.1：每轮核对"面板实际帧率"，避免重启/厂商策略改变后不同步。
# v6.2：强制关闭内核模块的 165Hz 实验开关。实测 165Hz（clock 532224 / link 1600 Mbps/lane）
#      面板能锁频但画面花屏，判定该 120Hz 原生屏的上限就是 144Hz。
# v6.3：加 PID 锁（用 $! 记录后台循环真实 PID，并校验该进程 cmdline），
#      避免脚本被重复执行时留下多个同步循环（多个循环本身无害，但白耗电）。
MODDIR=${0%/*}
STATE=/data/adb/plf110_144_unlock
SYS=/sys/module/plf110_144_mode/parameters
LOCK="$STATE/loop.pid"
mkdir -p "$STATE" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$STATE/log"; }

# 已有循环在跑就直接退出（并确认该 PID 确实是本脚本，避免 PID 复用误判）
if [ -f "$LOCK" ]; then
  OLDPID=$(cat "$LOCK" 2>/dev/null)
  if [ -n "$OLDPID" ] && kill -0 "$OLDPID" 2>/dev/null && grep -q 'plf110_144_unlock' "/proc/$OLDPID/cmdline" 2>/dev/null; then
    exit 0
  fi
fi

mode_id_for() {
  case "$1" in
    1) echo 2 ;;
    2) echo 3 ;;
    3) echo 0 ;;
    4) echo 1 ;;
    *) echo 0 ;;
  esac
}

fps_for() {
  case "$1" in
    1) echo 90 ;;
    2) echo 60 ;;
    3) echo 120 ;;
    4) echo 144 ;;
    *) echo 120 ;;
  esac
}

apply() {
  [ -e /sys/module/plf110_144_mode ] || { insmod /data/adb/modules/plf110_144/PLF110_144_Mode.ko >/dev/null 2>&1; sleep 2; }
  [ -e /sys/module/plf110_144_mode ] || return
  echo 0 > "$SYS/dry_run" 2>/dev/null
  [ "$(cat $SYS/retime 2>/dev/null)" = "1" ] && echo 0 > "$SYS/retime" 2>/dev/null
  # 高档位实验开关：本面板实测 150/165 花屏，除 144 外一律强制回 144
  HR=$(cat $SYS/mode165 2>/dev/null)
  if [ -n "$HR" ] && [ "$HR" != "0" ] && [ "$HR" != "144" ]; then
    echo 144 > "$SYS/mode165" 2>/dev/null
    log "high-rate forced back to 144Hz (was $HR; 150/165 corrupt this panel)"
    sleep 1
  fi
  [ "$(getprop sys.oplus.display.refreshrate.support_144hz_for_special_package)" != "1" ] && setprop sys.oplus.display.refreshrate.support_144hz_for_special_package 1
  [ "$(settings get system peak_refresh_rate)" != "144.0" ] && settings put system peak_refresh_rate 144.0
  [ "$(settings get system min_refresh_rate)" != "null" ] && settings delete system min_refresh_rate >/dev/null 2>&1

  RATE=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)
  [ -z "$RATE" ] && RATE=0
  WANT=$(fps_for "$RATE")
  LIVE=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  HOP=$(grep -o 'hopping=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  NEED=0
  [ "$LIVE" != "$WANT" ] && NEED=1
  # 144 档要求 DSI link 提到 1394（hopping=1），否则是"框架以为 144、面板还在 120"
  [ "$WANT" = "144" ] && [ "$HOP" != "1" ] && NEED=1
  if [ "$NEED" = "1" ]; then
    MID=$(mode_id_for "$RATE")
    if [ "$WANT" = "144" ]; then
      service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
      sleep 1
    fi
    service call SurfaceFlinger 1035 i32 "$MID" >/dev/null 2>&1
    sleep 1
    LIVE2=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
    HOP2=$(grep -o 'hopping=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
    log "sync: rate=$RATE want=${WANT}Hz was=${LIVE}Hz/hop${HOP} -> mode id $MID now=${LIVE2}Hz/hop${HOP2}"
  fi
}

(
  i=0
  while [ $i -lt 90 ]; do
    [ "$(getprop sys.boot_completed)" = "1" ] && break
    sleep 2; i=$((i+1))
  done
  sleep 10
  log 'refresh control v6.3 up'
  while true; do apply; sleep 3; done
) &
echo $! > "$LOCK" 2>/dev/null
exit 0
