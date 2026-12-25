#!/system/bin/sh
# PLF110 刷新率四档（合并版）· post-fs-data 阶段
#   1) 提前设置属性，让厂商框架尽早接受 144Hz 档位
#   2) 自动推导本固件面板驱动的结构偏移（panel_adapt.sh），使模块能适配非原厂固件
#   3) 按当前内核版本选 .ko 并加载；匹配不到就保持系统原样（不加载、不破坏）
#   4) 安全机制（沿用原作者设计）：
#      · 上次开机是内核 panic / watchdog / 硬复位 -> 自动建 disable 文件并拒载，代价只有一次重启
#      · 上次是 Android 安全模式 -> 以 dry_run=1（只读校验、不写显示寄存器）加载
#      · 想临时停用：touch /data/adb/plf110_refresh/inert （或点管理器的"执行"按钮）
MODDIR=${0%/*}
STATE=/data/adb/plf110_refresh
LOG="$STATE/autoload.log"
mkdir -p "$STATE" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

# --- 属性解锁（即使不加载 .ko 也先设上，重启换固件后仍然有效）---
setprop sys.oplus.display.refreshrate.support_144hz_for_special_package 1 2>/dev/null

# --- 面板结构偏移自动适配 ---
# 从本机 /proc/kallsyms 里读出面板驱动自己的符号，推算出 hook 需要的段内偏移，
# 作为模块参数传给 insmod；模块随后用内核的 ext->funcs 指针交叉校验，只认匹配的那组。
# 推导失败（例如内核没开 KALLSYMS_ALL）时留空，模块退回内建表，行为与旧版一致。
ARGS=""
if [ -f "$MODDIR/panel_adapt.sh" ]; then
  A="$(sh "$MODDIR/panel_adapt.sh" 2>/dev/null | head -n 1)"
  A="$(echo "$A" | tr -cd 'a-zA-Z0-9_=,;')"
  case "$A" in
  panel_flavors=?*)
    ARGS="$A"
    log "panel_adapt: $ARGS"
    ;;
  *)
    log "panel_adapt: 无候选，用内建表"
    ;;
  esac
fi

# v8.0：高频档（145/160/165）的选择跨重启持久化。
# 开机加载 ko 时就带上 hi_enable，模块会在第一轮探测里就注入那三条模式，
# SurfaceFlinger 开机第一次枚举看到的就是完整模式表 —— 开机后不需要任何
# HWC 重载，用户也看不到闪动。状态文件 hi.pref 由 service.sh 在开关变化时写。
HIARG=""
HISTATE="$(cat "$STATE/hi.pref" 2>/dev/null | tr -cd '0-9')"
if [ "$HISTATE" = "1" ]; then
  HIARG="hi_enable=1"
  log "hi: 开机恢复高频选择（insmod hi_enable=1）"
fi

# 7.4.5：可选的“厂商属性覆盖”—— 用来把某个挡路的厂商开关掰回来
#（例如 ro.vendor.oplus.display.forbid.refreshChange）。模块目录里的 props.override
# 每行写 "属性名 值"，开机时用 KernelSU 自带的 resetprop 覆盖（能改 ro 属性）。
# 默认文件里只有注释，不覆盖任何东西。
if [ -f "$MODDIR/props.override" ] && [ -x /data/adb/ksu/bin/resetprop ]; then
  while read -r K V; do
    [ -z "$K" ] && continue
    case "$K" in \#*) continue ;; esac
    /data/adb/ksu/bin/resetprop -n "$K" "$V" 2>/dev/null || /data/adb/ksu/bin/resetprop "$K" "$V" 2>/dev/null
    log "props.override: $K=$V"
  done < "$MODDIR/props.override"
fi

# --- 选 ko ---
KO="$(KO_MODDIR="$MODDIR" sh "$MODDIR/resolve_ko.sh" 2>/dev/null)"
if [ -z "$KO" ] || [ ! -f "$KO" ]; then
  log "unsupported kernel: $(uname -r) -> 保持系统原样，不加载任何 ko"
  echo "unsupported kernel $(uname -r)" > "$STATE/unsupported"
  exit 0
fi
echo "$KO" > "$STATE/ko_path" 2>/dev/null
rm -f "$STATE/unsupported" 2>/dev/null

# --- 版本变化时清掉 inert 标记（重装即生效）---
VER="$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" 2>/dev/null)"
if [ -n "$VER" ] && [ "$VER" != "$(cat "$STATE/version" 2>/dev/null)" ]; then
  echo "$VER" > "$STATE/version" 2>/dev/null
  rm -f "$STATE/inert" 2>/dev/null
  # 7.4.3：旧包可能残留 first_boot（只读首发标记），升级时一并清掉，
  # 保证从任何旧版本升上来都是“装完即可用”；想只读时点模块的“执行”按钮。
  rm -f "$MODDIR/first_boot" 2>/dev/null
  log "versionCode $VER installed -> inert/first_boot cleared"
fi

# --- 上次开机是否死在内核里 ---
REASON="$(getprop sys.boot.reason)"
BREASON="$(getprop ro.boot.bootreason)"
case "$REASON$BREASON" in
*panic* | *watchdog* | *hard_reset* | *shutdown,* | *oops*)
  rm -f "$STATE/inert" 2>/dev/null
  : > "$MODDIR/disable"
  log "previous boot reason='$REASON'/'$BREASON' -> DISABLED itself（删除 $MODDIR/disable 后重启可重试）"
  exit 0
  ;;
esac

# --- 上次是否安全模式 ---
SAFE="$(getprop persist.sys.safemode)"
if [ "$SAFE" = "1" ] || [ "$REASON" = "safe_mode" ] || [ "$BREASON" = "safe_mode" ]; then
  insmod "$KO" $ARGS $HIARG dry_run=1 2>>"$LOG"
  log "previous boot was SAFE MODE -> loaded INERT（正常重启会自动恢复）"
  exit 0
fi

# --- inert / live ---
if [ -n "$PLF110_DRY_RUN" ]; then
  DRY_RUN="$PLF110_DRY_RUN"
elif [ -f "$STATE/inert" ]; then
  DRY_RUN=1
elif [ -f "$MODDIR/first_boot" ]; then
  # v7.4.2 安全首发：装完第一次开机强制只读（一个显示参数都不写）。
  # 确认能正常开机后，在管理器里点一下模块的“执行”按钮即可放开。
  DRY_RUN=1
  log "first_boot marker present -> READ-ONLY first boot (点执行按钮可放开)"
else
  DRY_RUN=0
fi

log "kernel=$(uname -r) ko=$KO boot reason='$REASON' -> dry_run=$DRY_RUN"

# --- v7.4.4：可选的“关掉系统自动刷新率线程”（模块目录里有 nothread 标记才做）---
# 确认要加载模块之后才动它；关掉后 ColorOS 的后台调档线程不再每隔几秒把档位抢回 120。
if [ -f "$MODDIR/nothread" ]; then
  setprop sys.oplus.display.refreshrate.thread false 2>/dev/null
  log "nothread: sys.oplus.display.refreshrate.thread=false"
fi

# --- 7.4.9：内置 vendor144 补丁（让厂商框架自己认 144，治“前台应用把档位抢回 120”）---
# 只在“内核匹配到对应 ko 且本次是正常模式（非只读/安全模式）”时打；novendor 标记可关掉。
# post-fs-data 在 system_server 之前，所以改完当次开机框架就会读到。
if [ "$DRY_RUN" = "0" ] && [ -f "$MODDIR/vendor144.sh" ]; then
  if sh "$MODDIR/vendor144.sh" auto 2>>"$LOG"; then
    log "vendor144: auto ok"
  else
    log "vendor144: auto 未通过（下次开机或手动 apply 再试）"
  fi
fi

if [ "$DRY_RUN" = "1" ]; then
  insmod "$KO" $ARGS $HIARG dry_run=1 2>>"$LOG" && exit 0
else
  insmod "$KO" $ARGS $HIARG 2>>"$LOG" && exit 0
fi

# 兜底：DRM 栈还没就绪时最多重试 30 秒
(
  i=0
  while [ $i -lt 15 ]; do
    sleep 2
    if [ "$DRY_RUN" = "1" ]; then
      insmod "$KO" $ARGS $HIARG dry_run=1 2>>"$LOG" && break
    else
      insmod "$KO" $ARGS $HIARG 2>>"$LOG" && break
    fi
    i=$((i + 1))
  done
  log "autoload finished (dry_run=$DRY_RUN)"
) &
exit 0

# 7.5.11（审计 A6）：每次开机先把面板超频清成 144 —— 干净起点。
# 上次模块被强停/崩溃时面板可能还带着 1452/1600 的链路；这里先退回安全值，
# 用户确认过的高频档由 service.sh 起来后重新应用（意图存在 plf110_high_rate 里）。
if [ -w /sys/module/plf110_144_mode/parameters/mode165 ]; then
  CUR=$(cat /sys/module/plf110_144_mode/parameters/mode165 2>/dev/null)
  if [ -n "$CUR" ] && [ "$CUR" != "0" ] && [ "$CUR" != "144" ]; then
    echo 0 > /sys/module/plf110_144_mode/parameters/mode165 2>/dev/null
    log "boot: mode165 $CUR -> 0（干净起点）"
  fi
fi
