#!/system/bin/sh
# PLF110 刷新率四档（合并版）v7.3 · late_start service
#   ① 确保内核模块已加载（用 post-fs-data 选定的 ko，或按当前内核重新解析）
#   ② 同步循环：读【设置>显示与亮度>屏幕刷新率】的档位 -> SurfaceFlinger 切档 -> 校验实际帧率与 DSI link
#   ③ 面板超频档 150/165 默认关闭，只有工具显式开启（use165 标记）才放行（7.5.0）
#   ④ PID 锁：脚本被重复执行时不会留下多个同步循环
MODDIR=${PLF110_MODDIR:-${0%/*}}
STATE=${PLF110_STATE:-/data/adb/plf110_refresh}
MODSYS=${PLF110_MODSYS:-/sys/module/plf110_144_mode}
SYS=${PLF110_SYS:-$MODSYS/parameters}
# 8.0.4：**已在真机验证过 145Hz 的内核白名单**（空格分隔，可用 * 通配尾部）。
#   只有列出在内核才会把 caps_145 置 1（设置页才允许选 145）；其余内核一律走老方案（144 及以下），
#   同时保留多固件自适应（面板偏移自检 + ko 前缀回退）。
# 8.1.0：本包 ko 已覆盖 7 个内核（ColorOS 15 全系 + 16），但 145 仍只放行下面这一个 ——
#   其余内核的 145 是「代码上支持、实测未验」，等用户实测通过再逐个加进来。
VERIFIED_145_KERNELS="6.1.157-android14-11-o-ga05da223fb30"
LOCK="$STATE/loop.pid"
mkdir -p "$STATE" 2>/dev/null

# v8.0：高频档人工测试标记（hitier.sh 放的）。它在 /data 里会跨重启存活，
# 开机必须清掉，否则同步循环会一直停手（不钉档、不切档）。
rm -f "$STATE/hi.test" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$STATE/sync.log"; }

# BETA 8.2.0-beta（夜间研究）：自动开启 aod_vfp_fix（AOD 退出 porch 表 72 → 144/145 档 dyn.vfp）
#   只在 ko 带该参数（v8.2.2+）时生效；后台等待模块加载（最多 60 秒），不阻塞主流程
(
  _i=0
  while [ "$_i" -lt 60 ]; do
    if [ -w /sys/module/plf110_144_mode/parameters/aod_vfp_fix ]; then
      case "$(cat /sys/module/plf110_144_mode/parameters/aod_vfp_fix 2>/dev/null)" in
        1|Y|y) ;;
        *) echo 1 > /sys/module/plf110_144_mode/parameters/aod_vfp_fix 2>/dev/null
           log "beta: aod_vfp_fix=1" ;;
      esac
      break
    fi
    _i=$((_i + 1)); sleep 1
  done
) &

# 已有循环在跑就直接退出（并确认该 PID 确实是本脚本）
if [ -f "$LOCK" ]; then
  OLDPID=$(cat "$LOCK" 2>/dev/null)
  if [ -n "$OLDPID" ] && kill -0 "$OLDPID" 2>/dev/null && grep -q 'plf110_refresh' "/proc/$OLDPID/cmdline" 2>/dev/null; then
    exit 0
  fi
fi

KO="$(cat "$STATE/ko_path" 2>/dev/null)"
[ -n "$KO" ] && [ -f "$KO" ] || KO="$(KO_MODDIR="$MODDIR" sh "$MODDIR/resolve_ko.sh" 2>/dev/null)"

# 面板结构偏移候选（post-fs-data 阶段推导好的缓存；为空则模块用内建表）
ARGS="$(sh "$MODDIR/panel_adapt.sh" cached 2>/dev/null | head -n 1 | tr -cd 'a-zA-Z0-9_=,;')"
case "$ARGS" in panel_flavors=?*) ;; *) ARGS="" ;; esac

# v8.0：注入 145/160/165 之后，SurfaceFlinger 的 display mode id 会随模式表位置
# 漂移，写死 4->1 会切错档（实测过：8 条表时 id 1 从 144 变成了 165）。
# 这里改成从 SurfaceFlinger 自己的 displayModes 表按帧率查 id —— 那张表就是
# `service call SurfaceFlinger 1035 i32 <id>` 实际索引的表，所以它永远是“真值”，
# 不被 DisplayManager 的缓存（dumpsys display）和内核模式表的时间差影响。
# 查不到（SurfaceFlinger 没在跑等）才退回原来的静态映射。
mode_id_for_fps() {
  case "$1" in
    1) echo 90 ;;
    2) echo 60 ;;
    3) echo 120 ;;
    4) echo 144 ;;
    *) echo "" ;;
  esac
}

sf_mode_id_for_fps() {
  # 只取内置屏（第一块 Display）那一块，避免投屏/虚拟屏的模式表混进来
  dumpsys SurfaceFlinger --displays 2>/dev/null \
    | awk '/^Display /{n++} n>=2{exit} {print}' \
    | grep -E '^ +\{id=[0-9]+,' \
    | grep -E "vsyncRate=${1}\.0" | head -n 1 \
    | sed -n 's/.*{id=\([0-9][0-9]*\),.*/\1/p'
}

# 内核模式表条数 == 框架模式表条数 才认为两边同步。
# HWC 重载期间这两个数会短暂不一致（实测过：内核 8 / 框架 5，反过来也出现过），
# 此时任何映射都可能把 id 指到别的档位上（实测过 id 1 从 144 变成 165），
# 所以这种时候宁可什么都不切。
mode_tables_synced() {
  SYS=${SYS:-${MODSYS:-/sys/module/plf110_144_mode}/parameters}
  KAV=$(grep -o 'avail=[0-9]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  # 8.0.4 修复：读不出来 = 无法判断 = **不同步**（return 1）。
  #   原来这里 return 0（shell 里 0 是成功），会把"未知"当成"已同步"，
  #   随后按兜底表把 id 指过去，可能切到相邻档位。
  case "$KAV" in ''|*[!0-9]*) return 1 ;; esac
  SFN=$(dumpsys SurfaceFlinger --displays 2>/dev/null \
        | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,')
  case "$SFN" in ''|*[!0-9]*) return 1 ;; esac
  [ "$KAV" = "$SFN" ]
}

mode_id_for() {
  mode_tables_synced || { echo ""; return; }
  F=$(mode_id_for_fps "$1")
  if [ -n "$F" ]; then
    M=$(sf_mode_id_for_fps "$F")
    case "$M" in
      ''|*[!0-9]*) ;;
      *) echo "$M"; return ;;
    esac
  fi
  case "$1" in
    1) echo 2 ;;
    2) echo 3 ;;
    3) echo 0 ;;
    4) echo 1 ;;
    *) echo 0 ;;
  esac
}

# 7.5.8：写完 mode165 必须让框架重新选一次显示模式，否则面板还按旧时序跑
#（链路变了、帧率没变，画面时序不一致就会花屏）
force_reselect() {
  M2=$(mode_id_for "$RATE")
  [ -n "$M2" ] || return 0
  service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
  sleep 1
  service call SurfaceFlinger 1035 i32 "$M2" >/dev/null 2>&1
}

# v8.0 第 3 步：HWC reload
#
# 注入/摘除 145/160/165 之后，内核的模式表变了，但 SurfaceFlinger 只在 HWC 重新
# 枚举时才更新自己的 displayModes：实测「内核 8 条、框架还停在 5 条」会一直卡着，
# 手动 setprop ctl.restart vendor.hwcomposer-3-2 之后立刻变成 8 条。
# 作者（lenluxue）的做法也是「开机动画结束后重启一次 vendor HWC」。
# 这里按两个时机触发：①每次开机一次（用 boot_id 去重，不会反复重启）；
# ②hi_enable 每次变化（开启/关闭）一次，让刚注入或刚摘掉的高频档立刻反映到框架。
HWC_SVC=vendor.hwcomposer-3-2

hwc_reload() {
  REASON="$1"
  BID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null | tr -d '-')
  [ -n "$BID" ] || BID=0
  # 8.0.4：15 秒内不重复重载（防止任何形式的循环重载把系统拖崩）
  _hl=$(cat "$STATE/hwc.reload.last" 2>/dev/null | tr -cd '0-9')
  _hn=$(date +%s 2>/dev/null)
  case "$_hn" in ''|*[!0-9]*) _hn=0 ;; esac
  if [ -n "$_hl" ] && [ "$_hn" -gt 0 ] && [ $((_hn - _hl)) -lt 15 ]; then
    log "hwc: 15 秒内已重载过，跳过本次（$REASON）"
    return 0
  fi
  echo "$_hn" > "$STATE/hwc.reload.last" 2>/dev/null
  if [ "$REASON" = "boot" ]; then
    [ "$(cat "$STATE/hwc.reload.boot" 2>/dev/null)" = "$BID" ] && return 0
    echo "$BID" > "$STATE/hwc.reload.boot" 2>/dev/null
  fi
  # 开机动画还没退时不要重启 HWC（作者文档里踩过：会卡第一屏）。
  # 开机那次交给上面的「框架表落后」兜底分支，动画退出后才做。
  if [ "$REASON" != "boot" ] && [ "$(getprop service.bootanim.exit 2>/dev/null)" != "1" ]; then
    return 0
  fi
  log "hwc: 重载 $HWC_SVC（$REASON）让框架重新枚举模式表"
  # 后台执行，别把同步循环卡住。重启之后必须再强制重选一次档位：
  #   SurfaceFlinger 会自己恢复重启前的 activeMode，但那一次恢复**不经过**
  #   MTK 的 param_set，模块的 boost/link 状态就停在重启前的默认值上
  #   （实测：框架 activeMode=144，模块报 active_fps=120 / link=1162）。
  #   清成 id 0 再设目标 id，才会重新走一遍完整链路。
  (
    sleep 1
    setprop ctl.restart "$HWC_SVC"
    sleep 5
    R=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)
    case "$R" in
      0|1|2|3|4)
        MID=$(mode_id_for "$R")
        if [ -n "$MID" ]; then
          service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
          sleep 1
          service call SurfaceFlinger 1035 i32 "$MID" >/dev/null 2>&1
        fi
        ;;
    esac
  ) >/dev/null 2>&1 &
  return 0
}

# 8.0.5：**同步**重载 HWC。
#   8.0.3 里 145 的切换就是"setprop 重启 -> sleep 7 -> 钉档 -> 重选"，稳定；
#   8.0.4 改成后台重载后，主循环在同一时间继续调 service call，两个重选撞在一起
#   会把 SurfaceFlinger 打崩 -> 系统重启。这里恢复同步，并在内部做 15 秒去重。
hwc_restart_now() {
  REASON="$1"
  _hn=$(date +%s 2>/dev/null)
  case "$_hn" in ''|*[!0-9]*) _hn=0 ;; esac
  # 8.0.5：去重必须**按原因**——原来只看时间，导致"145 进入后 15 秒内退回 144"时
  # 退出的重载被吞掉，框架停在 145、面板已经回 144（错配）。
  _lr=$(cat "$STATE/hwc.reload.reason" 2>/dev/null)
  _hl=$(cat "$STATE/hwc.reload.last" 2>/dev/null | tr -cd '0-9')
  if [ -n "$_hl" ] && [ "$_hn" -gt 0 ] && [ $((_hn - _hl)) -lt 15 ] && [ "$_lr" = "$REASON" ]; then
    log "hwc: 15 秒内已用同样原因重载过，跳过本次（$REASON）"
    return 0
  fi
  echo "$_hn" > "$STATE/hwc.reload.last" 2>/dev/null
  echo "$REASON" > "$STATE/hwc.reload.reason" 2>/dev/null
  log "hwc: 重载 $HWC_SVC（$REASON，同步）让框架重新枚举模式表"
  setprop ctl.restart "$HWC_SVC" >/dev/null 2>&1
  # 8.0.5：不再死等 7 秒 —— 轮询 SurfaceFlinger 是否已经回来（通常 3~4 秒，最多 8 秒）
  _w=0
  while [ "$_w" -lt 8 ]; do
    sleep 1
    _w=$((_w + 1))
    _sf=$(service check SurfaceFlinger 2>/dev/null | grep -c found)
    _am=$(dumpsys SurfaceFlinger --displays 2>/dev/null | grep -c 'activeMode=')
    if [ "$_sf" = "1" ] && [ "$_am" -ge 1 ]; then
      log "hwc: SurfaceFlinger 已就绪（等了 ${_w}s）"
      break
    fi
  done
  settings put secure oplus_customize_screen_refresh_rate 4 >/dev/null 2>&1
  sleep 1
  return 0
}

# 7.5.15（代码检查）：钉档签名要读系统份 + 排序 + cksum，不能每轮循环都算
#（那是每 3 秒扫一份 190KB 配置）。用系统份与名单文件的 mtime/size 当缓存键，变了才重算。
pinsig_cached() {
  VK=$(stat -c '%Y-%s' "$SYS" 2>/dev/null | tr -cd '0-9-')
  PK=$(stat -c '%Y-%s' "$MODDIR/pin_list.txt" 2>/dev/null | tr -cd '0-9-')
  if [ -z "$VK" ]; then
    VK="m$(( $(date +%s 2>/dev/null | tr -cd '0-9') / 60 ))"
  fi
  KEY="$VK-$PK"
  CK=$(cat "$STATE/pin.cache.key" 2>/dev/null)
  if [ "$CK" != "$KEY" ]; then
    SV=$(sh "$MODDIR/vendor144.sh" pinsig 2>/dev/null)
    echo "$KEY" > "$STATE/pin.cache.key" 2>/dev/null
    echo "$SV" > "$STATE/pin.cache.sig" 2>/dev/null
  else
    SV=$(cat "$STATE/pin.cache.sig" 2>/dev/null)
  fi
  echo "$SV"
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
  if [ ! -e ${MODSYS:-/sys/module/plf110_144_mode} ]; then
    [ -n "$KO" ] && [ -f "$KO" ] && { insmod "$KO" $ARGS >/dev/null 2>&1; sleep 2; }
  fi
  if [ ! -e ${MODSYS:-/sys/module/plf110_144_mode} ]; then
    # 8.0.3：没有任何 ko 能加载（内核不支持 / 加载失败）-> 145 明确不可用。
    # 原来这里直接 return，caps 会保留上一次的值（可能是 1），设置页就会一直
    # 显示可用的 145、点了却没反应。现在明确写 0 并把残留意图清回 144。
    _C0=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
    [ "$_C0" != "0" ] && settings put secure plf110_caps_145 0 2>/dev/null
    _H0=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
    [ "$_H0" = "145" ] && settings put secure plf110_high_rate 144 2>/dev/null
    return
  fi

  # v8.0 高频档人工测试标记：必须在**所有**写操作之前判断。
  # （之前放在后面，结果 mode165=144 的保险块每轮都把重定时撤销，测试永远不生效。）
  if [ -f "$STATE/hi.test" ]; then
    sleep 3
    return
  fi
  # inert 标记存在时保持只读：这才是真正的"临时停用"（否则循环会在开机 10 秒后
  # 把 dry_run 清零，标记就形同虚设）
  # v7.4.4：只读标记存在 -> 保持 dry_run=1 并【直接停手】：不写系统设置、不切档。
  if [ -f "$STATE/inert" ] || [ -f "$MODDIR/first_boot" ]; then
    [ "$(cat "$SYS/dry_run" 2>/dev/null)" != "1" ] && echo 1 > "$SYS/dry_run" 2>/dev/null
    return
  fi
  # v7.4.4：dry_run 只在值真的变化时才写（旧版每轮都写，dmesg 会被刷屏）
  [ "$(cat "$SYS/dry_run" 2>/dev/null)" != "0" ] && echo 0 > "$SYS/dry_run" 2>/dev/null

  # v7.4.2：面板结构没通过校验（verified=0）时什么都不做 —— 不写系统设置、不命令
  # SurfaceFlinger 切档，避免“模式表里有 144、面板却没有对应参数”导致黑屏或反复闪屏
  V=$(grep -o 'verified=[01]' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  if [ "$V" = "0" ]; then
    if [ ! -f "$STATE/verified0.warned" ]; then
      : > "$STATE/verified0.warned" 2>/dev/null
      log "verified=0 -> 面板结构未通过校验，本次不做任何显示改动（不设 peak_refresh_rate、不切档）"
      [ "$(settings get system peak_refresh_rate 2>/dev/null)" = "144.0" ] && settings delete system peak_refresh_rate >/dev/null 2>&1
    fi
    return
  fi
  rm -f "$STATE/verified0.warned" 2>/dev/null

  # 7.4.9：内置 vendor144 补丁的 settings 项（settings 要 system_server，post-fs-data 阶段还没起来，
  # 这里补一次；补过就写 post.done 标记，同步循环不再重复）
  if [ -f "$MODDIR/vendor144.sh" ] && [ ! -f "$STATE/vendor144.post.done" ]; then
    sh "$MODDIR/vendor144.sh" post >/dev/null 2>&1
  fi

  # 7.4.5：retime（把所有档位都按 144 时序跑）只作为手动诊断开关，绝不自动开启 ——
  # 开着它 60/90/120 也会跑 144，"四档"就名存实亡了。这里始终把它清回 0。
  [ "$(cat $SYS/retime 2>/dev/null)" = "1" ] && echo 0 > "$SYS/retime" 2>/dev/null
  # 高档位保险（7.5.0 起改为“用户显式开启才放行”）：
  #   150/165 是面板超频，默认一律写回 144；只有模块目录里存在 use165 标记
  #   （工具 12/13-试150/165Hz 写的）才允许。试用窗口到期由 apply() 里的
  #   highrate 逻辑自动回退，无需重启。
  WH=$(cat "$MODDIR/use165" 2>/dev/null | tr -cd '0-9')
  case "$WH" in 145) ;; *) WH=144 ;; esac
  WS=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
  case "$WS" in 145) WH="$WS" ;; esac
  HR=$(cat $SYS/mode165 2>/dev/null)
  if [ "$WH" = "144" ] && [ -n "$HR" ] && [ "$HR" != "0" ] && [ "$HR" != "144" ]; then
    echo 144 > "$SYS/mode165" 2>/dev/null
    log "high-rate forced back to 144Hz (was $HR, 未开启高频档)"
    sleep 1
    # 8.0.1：从 145 退回 144 也必须让框架重枚举，否则框架仍显示 145（开发者选项/Scene
    # 读的是框架档位），用户看到的就是"切 144 和切 145 一样"。
    if [ "$HR" = "145" ]; then
      hwc_restart_now "145->144(guard)"
      settings put secure oplus_customize_screen_refresh_rate 4 >/dev/null 2>&1
      RATE=4   # 8.0.4：同上
      sleep 1
      force_reselect
      log "high-rate: 145 -> 144 已重载 HWC，框架重新枚举"
    fi
  fi
  [ "$(getprop sys.oplus.display.refreshrate.support_144hz_for_special_package)" != "1" ] && setprop sys.oplus.display.refreshrate.support_144hz_for_special_package 1

  # v7.4.4：关掉系统自己的“自动刷新率线程”（模块目录里有 nothread 标记时），
  # 它被关掉后就不再每隔几秒把档位抢回 120，144 能稳住。
  if [ -f "$MODDIR/nothread" ] && [ "$(getprop sys.oplus.display.refreshrate.thread)" != "false" ]; then
    setprop sys.oplus.display.refreshrate.thread false 2>/dev/null
    log "auto refresh-rate thread disabled (sys.oplus.display.refreshrate.thread=false)"
  fi

  # v8.0 第 3 步：hi_enable 变化（开启/关闭）-> 重载一次 HWC，让框架重新枚举
  HE=$(cat "$SYS/hi_enable" 2>/dev/null | tr -cd '0-9')
  [ -n "$HE" ] || HE=0
  # 缺省按 0 算（内核模块开机时 hi_enable 就是 0）：早先写成「读不到就当成当前值」，
  # 结果状态文件一直不落盘、第一次变化永远检测不到（实测 1->0 不触发重载）。
  HEP=$(cat "$STATE/hi.enable.prev" 2>/dev/null | tr -cd '0-9')
  [ -n "$HEP" ] || HEP=0
  if [ "$HE" != "$HEP" ]; then
    echo "$HE" > "$STATE/hi.enable.prev" 2>/dev/null
    # 持久化：下次开机在 insmod 时就带上 hi_enable，模式在开机阶段就注入好
    echo "$HE" > "$STATE/hi.pref" 2>/dev/null
    hwc_restart_now "hi_enable=$HE"
  fi
  # 开机兜底重载：只有「内核已经注入高频档，但框架的模式表还没跟上」才做，
  # 而且每次开机只做一次。
  #
  # 正常路径不该走到这里：hi 的选择持久化在 hi.pref，post-fs-data 在 insmod 时
  # 就带上 hi_enable=1，模块在第一轮探测里注入，SurfaceFlinger 开机第一次枚举
  # 看到的就是完整模式表 —— 用户看不到任何闪动。
  # 只有注入比 HWC 的枚举晚了一步（竞态）时，这里补一次，避免高频档“看不见”。
  AV=$(grep -o 'avail=[0-9]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  case "$AV" in ''|*[!0-9]*) AV=0 ;; esac
  if [ "$AV" -gt 5 ] && [ "$(getprop service.bootanim.exit 2>/dev/null)" = "1" ]; then
    SFN=$(dumpsys SurfaceFlinger --displays 2>/dev/null \
          | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,')
    case "$SFN" in ''|*[!0-9]*) SFN=0 ;; esac
    if [ "$SFN" -lt "$AV" ]; then
      hwc_reload boot
    fi
  fi

  RATE=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)

  # 8.0.4：2 秒防抖**移到 APK**（用户要求：点击后等 2 秒没再点才切换）。
  #   模块侧不再延迟普通切换，只保留两个薄保护：
  #     · 真正重载 HWC 前复核一次意图（见下方 145 分支）；
  #     · 重载等待可中断（每秒检查意图）。
  # 8.0.1 能力探测：145 档只存在于 8.0.1 的 ko（它有 hi_target 参数；v7.x 没有）。
  # 结果写给设置页 APK：不支持时它会隐藏 145 那一行，避免用户在老内核上点了没反应。
  # 8.0.4：两步判定 —— ① ko 支持 145（有 hi_target） ② 当前内核在验证白名单里
if [ -w "$SYS/hi_target" ]; then
  _KR=$(uname -r)
  _CAP=0
  for _VK in $VERIFIED_145_KERNELS; do
    case "$_VK" in
      *\*) case "$_KR" in ${_VK%\*}*) _CAP=1 ;; esac ;;
      *)    [ "$_KR" = "$_VK" ] && _CAP=1 ;;
    esac
    [ "$_CAP" = "1" ] && break
  done
  # 手动放行（调试用）：/data/adb/plf110_refresh/force_145
  [ -f "$STATE/force_145" ] && _CAP=1
  # 8.0.4 安全加固：未验证内核上**不允许**注入 145 档位（即使 hi.pref 残留为 1）。
  # 注入本身不改时序，但会让模式表多一条"面板没验证过"的档位，没必要冒这个险。
  if [ "$_CAP" = "0" ] && [ -w "$SYS/hi_enable" ]; then
    _HE1=$(cat "$SYS/hi_enable" 2>/dev/null | tr -cd '0-9')
    if [ "$_HE1" = "1" ]; then
      echo 0 > "$SYS/hi_enable" 2>/dev/null
      echo 0 > "$STATE/hi.pref" 2>/dev/null
      log "caps: 未验证内核 -> 已关闭 145 注入（hi_enable=0）"
    fi
  fi
else
  _CAP=0
fi
  _CAPOLD=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
  # 8.0.4：把模块自身版本写给 APK 校验（APK 无 root，读 secure settings 即可）
  _MV=$(grep -o '^version=.*' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
  _MVC=$(grep -o '^versionCode=.*' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
  # 8.0.4：**功能版本（FEAT）**——模块与 APK 用它对齐"有哪些能力"，不依赖版本号字符串。
  #   FEAT 1 = 145 档（144 及以下老方案 + 145 新方案 + caps 能力位）
  #   以后加功能就往上加，APK 按 FEAT 判断"这个模块支不支持我要的功能"。
  _MFEAT=$(cat "$MODDIR/feat" 2>/dev/null | tr -cd '0-9')
  case "$_MFEAT" in ''|*[!0-9]*) _MFEAT=1 ;; esac
  if [ "$(settings get secure plf110_feat 2>/dev/null)" != "$_MFEAT" ]; then
    settings put secure plf110_feat "$_MFEAT" 2>/dev/null
  fi
  if [ -n "$_MVC" ] && [ "$(settings get secure plf110_module_vc 2>/dev/null)" != "$_MVC" ]; then
    settings put secure plf110_module_v "$_MV" 2>/dev/null
    settings put secure plf110_module_vc "$_MVC" 2>/dev/null
    settings put secure plf110_feat "$_MFEAT" 2>/dev/null
  fi
  if [ "$_CAPOLD" != "$_CAP" ]; then
    settings put secure plf110_caps_145 "$_CAP" 2>/dev/null
    # 8.0.4：只在状态变化时记日志（原来每 3 秒刷一行，日志会涨得很快）
    if [ "$_CAP" = "1" ]; then
      log "caps: 内核 $(uname -r) 在 145 验证白名单 -> 开放 145"
    else
      log "caps: 内核 $(uname -r) 未验证 -> 145 关闭，走老方案（144 及以下）"
    fi
  fi
  # 8.0.3：老内核（v7.6.1 的 ko，没有 hi_target）自动回落到老方案：
  # 把任何残留的 145 意图清成 144，避免服务对老 ko 写 145 造成日志刷屏或异常状态。
  if [ "$_CAP" = "0" ]; then
    # 8.0.4 修复：只有"确定不支持"才清 145 意图。
    # 开机前几十秒 ko 可能还没加载完（sysfs 未就绪），此时 caps 也是 0；
    # 若无条件清意图，会把用户已经选好的 145 静默改回 144。
    _KRN=$(uname -r)
    _WL=0
    for _VK in $VERIFIED_145_KERNELS; do
      case "$_VK" in
        *\*) case "$_KRN" in ${_VK%\*}*) _WL=1 ;; esac ;;
        *)    [ "$_KRN" = "$_VK" ] && _WL=1 ;;
      esac
      [ "$_WL" = "1" ] && break
    done
    _HRX=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
    # 8.0.4：白名单内核但如果开机 2 分钟后 ko 仍未就绪（比如装的是老 ko），
    # 也要把 145 意图清掉，否则用户会看到"选了 145 却一直是 144"。
    _UT=${PLF110_FAKE_UPTIME:-$(cut -d. -f1 /proc/uptime 2>/dev/null)}
    case "$_UT" in ''|*[!0-9]*) _UT=0 ;; esac
    if { [ "$_WL" = "0" ] || [ "$_UT" -gt 120 ]; } && [ "$_HRX" = "145" ]; then
      settings put secure plf110_high_rate 144 2>/dev/null
      settings put secure plf110_high_applied 144 2>/dev/null
      settings put secure plf110_high_state ok 2>/dev/null
      log "caps: 当前内核不支持 145 -> 已回落 144（老方案）"
    fi
  fi
  # 8.0.1：ColorOS 在 HWC 重载后会把"极高"档位重置成 120，导致我们切完 144/145
  # 之后框架停在 120（表现就是"切了没反应 / 看起来还是 145"）。
  # plf110_tier_intent 是 APK 写的真实意图：4 = 用户要 144/145（极高），
  # 0/1/2/3 = 智能/90/60/120，这时绝不能钉回 4。
  {
    _INT=$(settings get secure plf110_tier_intent 2>/dev/null | tr -cd '0-9')
    # 8.0.3 审查：没有意图键时要不要默认"极高(4)"，取决于内核能力：
    #   caps=1（8.0.3 ko）：默认 4，否则 ColorOS 在 HWC 重载后把档位重置成 120 就没人钉回去；
    #   caps=0（老内核 v7.6.1 ko）：**不钉**，保持和 7.6.1 一致的行为（用户没装 APK 时，
    #   通过厂商设置页选的档位不该被我们每轮抢回 144）。
    case "$_INT" in
      ''|*[!0-9]*)
        if [ "${_CAP:-}" = "1" ]; then _INT=4; else _INT=""; fi
        ;;
    esac
    case "$RATE" in ''|*[!0-9]*) RATE="" ;; esac
    if [ "$_INT" = "4" ] && [ "$RATE" != "4" ]; then
      settings put secure oplus_customize_screen_refresh_rate 4 >/dev/null 2>&1
      log "tier: 意图=极高 但框架档位=$RATE -> 已钉回 4"
      RATE=4
    fi
  }
  case "$RATE" in
    ''|*[!0-4]*)
      # HWC 重载期间 settings 会短暂读不到/读到脏值：本轮直接跳过，不要把档位写成 0
      #（实测过：重启 HWC 后读空 -> 当成智能档 120，画面会白闪一下）
      sleep 1
      return ;;
  esac
  WANT=$(fps_for "$RATE")

  # 7.5.0：可选高频档（150/165 是面板超频，只有体质特别好的屏能稳）。
  #   目标值存在模块目录 use165 里；这里每轮把它同步给内核模块的 mode165 参数。
  _CAPNOW=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
  [ -n "$_CAPNOW" ] || _CAPNOW=1
  HIGH=$(cat "$MODDIR/use165" 2>/dev/null | tr -cd '0-9')
  case "$HIGH" in 145) ;; *) HIGH=144 ;; esac
  # 7.5.1：设置页 APK（LSPosed 模块）把选择写进 plf110_high_rate，优先用它。
  HS=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
  case "$HS" in
    145) [ "$_CAPNOW" = "1" ] && HIGH="$HS" || HIGH=144 ;;
    144) HIGH=144; rm -f "$MODDIR/use165" 2>/dev/null ;;
    *) HS="" ;;
  esac
  # 7.5.10 关键修复：**不要**把 WANT 改成 150/165！
  #   WANT 是"框架档位要跑多少 Hz"，下面用 [ "$WANT" != "144" ] 分档：
  #   一旦 WANT=150，模块会走"交还厂商"那条路并直接 return —— 144 分支里的
  #   mode165 同步块根本不会执行，这就是 150/165 一直切不动、而 144 正常的真正原因。
  #   超频目标只走 HIGH -> mode165，WANT 始终等于框架档位的帧率。
  # （7.5.11 审计 B1：这里原来还有一行没人用的 HIGH_INTENT，已删）
  # 试用窗口：切上去 180 秒内没执行「14-确认保留」，就自动回退 144，
  # 防止花屏/黑屏之后看不清也没法操作（重启后不会自动回到高频档）。
  TU=$(cat "$STATE/highrate.trial" 2>/dev/null); case "$TU" in ''|*[!0-9]*) TU=0 ;; esac
  # 设置页 APK 写的试用截止时间（0 = 已确认、长期生效）优先
  TS=$(settings get secure plf110_high_trial_until 2>/dev/null | tr -cd '0-9')
  case "$TS" in ''|*[!0-9]*) TS="" ;; esac
  if [ -n "$TS" ] && [ "$TS" != "0" ]; then TU="$TS"; fi
  if [ "$TU" != "0" ]; then
    TN=$(date +%s 2>/dev/null); case "$TN" in ''|*[!0-9]*) TN=0 ;; esac
    if [ "$TN" -gt 0 ] && [ "$TN" -ge "$TU" ]; then
      [ -w "$SYS/mode165" ] && echo 0 > "$SYS/mode165" 2>/dev/null
      force_reselect
      settings put secure plf110_high_applied 144 2>/dev/null
      rm -f "$MODDIR/use165" "$STATE/highrate.trial" "$STATE/highrate.boot.try" "$STATE/highrate.boot.rate" 2>/dev/null
      # 7.5.15（代码检查发现的真 bug）：这里原来写成 [ -n "$HS" ] && { ...清设置键... } ——
      # 只要 plf110_high_rate 是空的（设置库被清过、或只留下试用时间戳），过期时间戳就永远清不掉，
      # 这个块会【每一轮循环】执行一次：写 mode165=0 + force_reselect = 每 3 秒把显示模式重选一次，
      # 画面就是 144/120 来回跳。现在无条件清掉两个键（这才是"试用超时回退"该有的收尾）。
      settings put secure plf110_high_rate 144 2>/dev/null
      settings put secure plf110_high_trial_until 0 2>/dev/null
      HIGH=144; WANT=$(fps_for "$RATE")
      log "highrate: 试用窗口超时未确认 -> 已自动回退 144Hz（设置页/工具标记都已重置）"
    fi
  fi

  # v7.4.7：可选“调光联动”（模块目录里有 nosp 标记时启用）。
  # 部分固件上“单脉冲 / 类 DC 调光”与 144Hz 互斥（厂商特性名就叫
  # single_pulse_refreshrate_144_not_support），开着它选 144 会闪。
  # 启用后：选 144 -> 关掉单脉冲并记住原值；选其它档位 -> 还原原值。
  if [ -f "$MODDIR/nosp" ]; then
    CSP=$(settings get secure display_single_pulse_settings_switch 2>/dev/null)
    if [ "$WANT" = "144" ]; then
      if [ "$CSP" != "0" ]; then
        echo "$CSP" > "$STATE/single_pulse.saved" 2>/dev/null
        settings put secure display_single_pulse_settings_switch 0 2>/dev/null
        log "nosp: single-pulse dimming OFF at 144Hz (was '$CSP')"
      fi
    else
      if [ -f "$STATE/single_pulse.saved" ]; then
        SV=$(cat "$STATE/single_pulse.saved" 2>/dev/null)
        case "$SV" in ''|*[!0-9]*) SV=1 ;; esac
        settings put secure display_single_pulse_settings_switch "$SV" 2>/dev/null
        rm -f "$STATE/single_pulse.saved" 2>/dev/null
        log "nosp: single-pulse dimming restored to $SV"
      fi
    fi
  fi

  # ── 7.4.6 分档策略 ────────────────────────────────────────────────────────
  # 只有“144”这一档由模块接管（因为厂商框架里没有它的物理档）；60/90/120 三档
  # 完全交还厂商 —— 各是各的原生效果，模块既不插手也不抢档。
  if [ "$WANT" != "144" ]; then
    # 交还厂商：恢复动态切换、去掉钉死的 min、关掉极高档位标记
    if [ ! -f "$MODDIR/nothread" ]; then
      [ "$(getprop sys.oplus.display.refreshrate_thread)" != "true" ] && setprop sys.oplus.display.refreshrate_thread true 2>/dev/null
      [ "$(getprop sys.oplus.display.refreshrate.thread)" != "true" ] && setprop sys.oplus.display.refreshrate.thread true 2>/dev/null
    fi
    [ "$(settings get system min_refresh_rate)" != "null" ] && settings delete system min_refresh_rate >/dev/null 2>&1
    [ "$(settings get secure extreme_high_enable)" != "0" ] && settings put secure extreme_high_enable 0

    # 7.4.11：低档位改用 peak_refresh_rate 做“天花板”。
    # 原因：框架只在开机时读 defaultRateId，运行中改配置文件它不会重读（源码里 setDefaultRateId 有
    # "mDefaultRateId can not reset" 保护），所以切换档位后框架内存里的默认档可能还是上一档。
    # peak_refresh_rate 是框架会即时生效的上限，用它兜住，档位就不会被抢回 144。
    case "$RATE" in
      1) PK=90.0 ;;
      2) PK=60.0 ;;
      3) PK=120.0 ;;
      *) PK="" ;;
    esac
    if [ -n "$PK" ]; then
      [ "$(settings get system peak_refresh_rate)" != "$PK" ] && settings put system peak_refresh_rate "$PK" 2>/dev/null
    else
      [ "$(settings get system peak_refresh_rate)" != "null" ] && settings delete system peak_refresh_rate >/dev/null 2>&1
    fi
    # 7.4.8：档位必须真的落下去 —— 但只在你“刚改选过”时切一次，之后交还厂商（不抢档）。
    LA=$(cat "$STATE/last.applied.rate" 2>/dev/null)
    if [ "$LA" != "$RATE" ]; then
      MID=$(mode_id_for "$RATE")
      if [ -z "$MID" ]; then
        # 表还没同步：本轮不切，等 HWC 重载/下一轮（否则可能选到相邻档）
        sleep 1
        return
      fi
      service call SurfaceFlinger 1035 i32 "$MID" >/dev/null 2>&1
      echo "$RATE" > "$STATE/last.applied.rate" 2>/dev/null
  # 7.5.0/7.5.5：面板超频（150/165）只在 144 档下生效。这里不是 144 档 -> 内核模块一律退回 144
  # （7.5.5 修：原来加了 HIGH != 144 的前置条件，一旦用户在设置页选了普通档把 plf110_high_rate 写成 144，
  #   这个退回就被跳过了 —— 面板会带着 150/1600 的链路跑在 60/90/120 档上）。
  # 用户的高频意图（use165 标记 / plf110_high_rate）保留，回到 144 档时会自动恢复。
  if [ -w "$SYS/mode165" ]; then
    CUR=$(cat "$SYS/mode165" 2>/dev/null | tr -cd '0-9')
    if [ -n "$CUR" ] && [ "$CUR" != "144" ]; then
      echo 0 > "$SYS/mode165" 2>/dev/null
      force_reselect
      settings put secure plf110_high_applied 144 2>/dev/null
      log "highrate: 当前不是 144 档 -> 面板超频退回 144（was $CUR；高频意图保留）"
    fi
  fi
      sleep 1
      L1=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
      log "apply tier $RATE (${WANT}Hz) -> mode id $MID now=$L1 Hz"
    fi
    # 7.4.11：框架默认档（defaultRateId 末位）跟着档位走；智能档(0) 用 3（交还厂商时的原值）
    if [ -f "$MODDIR/vendor144.sh" ]; then
      TA="$RATE"
      [ "$TA" = "0" ] && TA=3
      TR=$(cat "$STATE/tier.applied" 2>/dev/null)
      if [ "$TR" != "$TA" ]; then
        sh "$MODDIR/vendor144.sh" tier "$TA" >/dev/null 2>&1 && { echo "$TA" > "$STATE/tier.applied" 2>/dev/null; log "tier: 框架默认档对齐到 $TA 并热加载"; }
      fi
    fi
    # 7.4.10：开了钉档（$MODDIR/pin）时，钉住名单跟着档位改；智能档(0)=撤掉钉档交还厂商
    if [ -f "$MODDIR/pin" ] && [ -f "$MODDIR/vendor144.sh" ]; then
      PR=$(cat "$STATE/pin.rate" 2>/dev/null | tr -cd '0-9')
      PSIG=$(cat "$STATE/pin.sig" 2>/dev/null)
      SIG=$(pinsig_cached)
      if [ "$RATE" = "0" ]; then
        if [ -n "$PR" ]; then sh "$MODDIR/vendor144.sh" pin-off >/dev/null 2>&1 && log "pin: 智能档 -> 撤掉钉档"; fi
      elif [ "$PR" != "$RATE" ] || [ "$PSIG" != "$SIG" ]; then
        if sh "$MODDIR/vendor144.sh" pin "$RATE" >/dev/null 2>&1; then
          log "pin: 重新钉住（档位 $RATE，名单签名 $SIG）"
          echo "$SIG" > "$STATE/pin.sig" 2>/dev/null
        fi
      fi
    fi
    rm -f "$STATE/fight.count" "$STATE/fight.last" 2>/dev/null
    return
  fi

  # 144 档：接管。组合取自当年实测有效的“稳定模式”（stable.sh）：
  #   ① 关掉厂商动态切换（它就是把档位抢回去的那个线程）
  #   ② 解锁极高档位 extreme_high_enable=1（把 render 上限抬到 144，关键一步）
  #   ③ peak_refresh_rate=144 + 框架默认档(defaultRateId 末位)对齐到 144（7.4.11，不再写 min_refresh_rate）
  #   ④ 之后只在需要时对齐一次（带失败退避），不做无脑重试
  [ "$(getprop sys.oplus.display.refreshrate_thread)" != "false" ] && setprop sys.oplus.display.refreshrate_thread false 2>/dev/null
  [ "$(getprop sys.oplus.display.refreshrate.thread)" != "false" ] && setprop sys.oplus.display.refreshrate.thread false 2>/dev/null
  [ "$(settings get secure extreme_high_enable)" != "1" ] && settings put secure extreme_high_enable 1
  [ "$(settings get system peak_refresh_rate)" != "144.0" ] && settings put system peak_refresh_rate 144.0
  # 7.4.11：不再写 min_refresh_rate。框架的 resetMinRefreshRate() 只要看到 min>60 就强写回 0，
  # 写它=每轮都触发一次框架重决策（日志里的 force reset MIN_REFRESH_RATE 就是这么来的），
  # 反而变成“模块和框架互相抢”。这里改成清掉它，让框架别为它再决策一次。
  [ "$(settings get system min_refresh_rate)" != "null" ] && settings delete system min_refresh_rate >/dev/null 2>&1
  echo "$RATE" > "$STATE/last.applied.rate" 2>/dev/null
  # 7.5.0：144 档下把高频目标（150/165）同步给内核模块的 mode165。
  #   内核那一侧会同时改写“注入模式的时钟”和所有槽位的 DSI 链路（144=1394 / 150=1452 / 165=1600 Mbps/lane）。
  if [ -w "$SYS/mode165" ]; then
    CUR=$(cat "$SYS/mode165" 2>/dev/null | tr -cd '0-9'); case "$CUR" in ''|*[!0-9]*) CUR=144 ;; esac
    if [ "$CUR" != "$HIGH" ]; then
      if [ "$HIGH" = "144" ]; then
        # 7.5.9：从超频退回 144 —— 只做一次重选把时序恢复一致，之后不再碰模式
        echo 144 > "$SYS/mode165" 2>/dev/null
        sleep 1
        # 从 145 退回 144 也要重枚举，否则框架还显示 145 而面板已经按 144 跑。
        if [ "$CUR" = "145" ]; then
          hwc_restart_now "145->144"
          settings put secure oplus_customize_screen_refresh_rate 4 >/dev/null 2>&1
          RATE=4   # 8.0.4：同上
          sleep 1
        fi
        force_reselect
        settings put secure plf110_high_applied 144 2>/dev/null
        log "highrate: 退出超频 -> mode165 回到 144（只重选一次）"
      else
        # 只有"用户明确要 150/165"时才强制重选；144 这一档交给下面的 NEED/HOP 逻辑，
        # 绝不在这里反复强制（7.5.8 就是因为在 144 档也不停 force_reselect，
        # 把用户选的 60/90/120 顶回 144，表现成"档位切不动了"）
        # 8.0.4：开机动画还没退时不要动 145（作者文档里踩过：重载 HWC 会卡第一屏）。
        # 这种情况下等到下一轮（服务每 3 秒一轮），动画退出后再走。
        if [ "$HIGH" = "145" ] && [ "$(getprop service.bootanim.exit 2>/dev/null)" != "1" ]; then
          log "highrate: 开机动画未结束，145 切换延后"
          sleep 5
          return
        fi
        echo "$HIGH" > "$SYS/mode165" 2>/dev/null
        sleep 1
        # 8.0.1：145 档要框架也认（开发者选项/Scene 读的是框架档位）。
        # 就地重定时只改了内核模式对象，框架仍缓存 144 —— 必须重启一次 HWC 让它重枚举。
        # 这一步只在 145 档做，144 及以下绝不重载。
        if [ "$HIGH" = "145" ]; then
          # 8.0.4：重载前再读一次意图 —— 用户可能在这 1 秒内已经改点了。
          _HRNOW=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
          case "$_HRNOW" in
            144|120|90|60)
              echo 144 > "$SYS/mode165" 2>/dev/null
              log "highrate: 意图已改为 ${_HRNOW}Hz，取消本次 145 重载"
              return
              ;;
            *) : ;;   # 145 或读不到（settings 报错）-> 继续
          esac
          # 8.0.5：**同步**重载（后台重载 + 主循环重选 = SF 崩溃）
          hwc_restart_now "145"
          # 重载后复查：用户在 8 秒黑屏里改主意了，就别再重选到 145
          _hr2=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
          case "$_hr2" in
            144|120|90|60)
              echo 144 > "$SYS/mode165" 2>/dev/null
              log "highrate: 重载后意图为 ${_hr2}Hz，不再重选到 145"
              return
              ;;
            *) : ;;
          esac
          # ColorOS 在 HWC 重载后会把"极高"档位重置成 120，导致我们切完落到 120。
          # 重载后必须把框架档位重新钉回 4（极高），再重选。
          settings put secure oplus_customize_screen_refresh_rate 4 >/dev/null 2>&1
          RATE=4   # 8.0.4：force_reselect 按本轮的 RATE 选 id，重载后必须同步
          sleep 1
        fi
        log "highrate: 内核模块高频目标 $CUR -> $HIGH Hz（面板超频，只有体质好的屏能稳）"
        rm -f "$STATE/fight.count" "$STATE/fight.last" 2>/dev/null
        TRY=0
        L=""
        while [ $TRY -lt 3 ]; do
          force_reselect
          sleep 2
          L=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
          [ "$L" = "$HIGH" ] && break
          TRY=$((TRY + 1))
        done
        LK=$(grep -o 'link=[0-9]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
        if [ "$L" = "$HIGH" ]; then
          settings put secure plf110_high_applied "$HIGH" 2>/dev/null
          settings put secure plf110_high_state ok 2>/dev/null
          log "highrate: $HIGH Hz 已生效（active_fps=$L link=$LK，试了 $((TRY + 1)) 轮）"
          rm -f "$STATE/fight.count" "$STATE/fight.last" 2>/dev/null
        else
          echo 0 > "$SYS/mode165" 2>/dev/null
          force_reselect
          rm -f "$MODDIR/use165" "$STATE/highrate.trial" 2>/dev/null
          settings put secure plf110_high_rate 144 2>/dev/null
          settings put secure plf110_high_trial_until 0 2>/dev/null
          settings put secure plf110_high_applied 144 2>/dev/null
          settings put secure plf110_high_state fail 2>/dev/null
          # 7.5.13：失败的档位直接从"已确认"名单里摘掉 + 留失败标记，
          # 免得残留的 trusted / 意图键反复重试（每次重试都是一次强制重选 = 画面跳一下）
          TB=$(settings get secure plf110_high_trusted 2>/dev/null | tr -d ' ')
          if [ -n "${TB}" ]; then
            NEWTB=$(printf '%s\n' "$TB" | tr ',' '\n' | grep -v "^$HIGH$" | tr '\n' ',' | sed 's/,$//')
            settings put secure plf110_high_trusted "${NEWTB}" 2>/dev/null
          fi
          echo "$(date +%s 2>/dev/null)" > "${STATE}/highrate.failed.${HIGH}" 2>/dev/null
          log "highrate: $HIGH Hz 没切上去（active_fps=$L）-> 已退回 144、清掉意图、标记 state=fail"
        fi
      fi
    else
      # 7.5.11（审计 A1）：先读后写，别每轮循环都写一次设置
      AP=$(settings get secure plf110_high_applied 2>/dev/null | tr -cd '0-9')
      [ "$AP" != "$HIGH" ] && settings put secure plf110_high_applied "$HIGH" 2>/dev/null
    fi
  fi
  # 7.5.2：本次开机第一次真正应用超频档时留个时间戳；3 分钟内又重启 -> 下次开机自动判为不可用
  if [ "$HIGH" != "144" ] && [ -f "$STATE/highrate.boot.armed" ]; then
    echo "$(date +%s 2>/dev/null)" > "$STATE/highrate.boot.try" 2>/dev/null
    echo "$HIGH" > "$STATE/highrate.boot.rate" 2>/dev/null
    rm -f "$STATE/highrate.boot.armed" 2>/dev/null
    log "highrate: 本次开机已应用 $HIGH Hz（若 3 分钟内又重启，下次开机自动判为不可用并回退）"
  fi
  # 7.4.11：把框架自己的“默认档位”（defaultRateId 最后一位）对齐到 144 并让框架热读，
  # 这样框架的基线也是 144，就不再和模块对着切了。
  if [ -f "$MODDIR/vendor144.sh" ]; then
    TR=$(cat "${STATE}/tier.applied" 2>/dev/null)
    # 7.5.14：不只看自己的标记，直接读数据份里 defaultRateId 的实际值 ——
    # 7.5.14：不只看自己的标记，直接读数据份里 defaultRateId 的实际值。
    # 7.5.15（代码检查）：这句要 grep 一份 190KB 的配置，不能每轮都跑 —— 改成 60 秒查一次；
    #                     读不到值时保持"未检查"，不拿空值去反复对齐。
    TCK=$(date +%s 2>/dev/null); case "$TCK" in ''|*[!0-9]*) TCK=0 ;; esac
    TCL=$(cat "$STATE/tier.check.last" 2>/dev/null); case "$TCL" in ''|*[!0-9]*) TCL=0 ;; esac
    DOCHK=0
    [ "$TR" != "4" ] && DOCHK=1
    [ "$TCK" -gt 0 ] && [ $((TCK - TCL)) -ge 60 ] && DOCHK=1
    LAST=""
    if [ "$DOCHK" = "1" ]; then
      echo "$TCK" > "$STATE/tier.check.last" 2>/dev/null
      DFL=$(grep -o 'defaultRateId="[0-9-]*"' /data/system/refresh_rate_config.xml 2>/dev/null | head -1 | tr -cd '0-9-')
      [ -n "$DFL" ] && LAST=${DFL##*-}
    fi
    if [ "$TR" != "4" ] || { [ -n "$LAST" ] && [ "$LAST" != "4" ]; }; then
      sh "$MODDIR/vendor144.sh" tier 4 >/dev/null 2>&1 && { echo 4 > "$STATE/tier.applied" 2>/dev/null; log "tier: 框架默认档对齐到 4(144Hz) 并热加载"; }
    fi
  fi
  # 7.4.10：开了钉档就按 144 档重钉一次（名单见模块目录 pin_list.txt）
  if [ -f "$MODDIR/pin" ] && [ -f "$MODDIR/vendor144.sh" ]; then
    PR=$(cat "$STATE/pin.rate" 2>/dev/null | tr -cd '0-9')
    PSIG=$(cat "$STATE/pin.sig" 2>/dev/null)
    SIG=$(pinsig_cached)
    if [ "$PR" != "4" ] || [ "$PSIG" != "$SIG" ]; then
      if sh "$MODDIR/vendor144.sh" pin 4 >/dev/null 2>&1; then
        log "pin: 重新钉住（档位 4，名单签名 $SIG）"
        echo "$SIG" > "$STATE/pin.sig" 2>/dev/null
      fi
    fi
  fi
  # 7.4.15：游戏场景（治《和平精英》里 144 反复掉到 0 又被拉回 144）
  #   厂商配置里的游戏条目（含 com.tencent.tmgp.pubgmhd）是 rateId="3-1-2-3" +
  #   disableViewOverride="true" + adfr="true"：厂商对游戏一律按 120 请求，并且忽略游戏
  #   自己的请求。模块强切 144，它就把 120 拉回来 —— 每次来回都是一次显示模式重设
  #   （画面停一下，游戏里帧率就显示 0）。本版：① 游戏也进钉档名单（追加 4-4-4-4 覆盖厂商
  #   条目，两边一致，顺带关掉游戏条目的 ADFR 硬切）；② 兜底自愈：游戏里显示模式仍被反复
  #   重选（60 秒 ≥6 次）就自动让路 5 分钟；③ sh fight.sh gamepass 让厂商完全接管游戏。
  NOW=$(date +%s 2>/dev/null); case "$NOW" in ''|*[!0-9]*) NOW=0 ;; esac
  FG=$(cat "$STATE/fg.pkg" 2>/dev/null)
  FGT=$(cat "$STATE/fg.time" 2>/dev/null); case "$FGT" in ''|*[!0-9]*) FGT=0 ;; esac
  if [ "$FGT" = "0" ] || [ $((NOW - FGT)) -ge 15 ]; then
    FG=$(dumpsys activity activities 2>/dev/null | grep -m1 -E "topResumedActivity|ResumedActivity" | sed -n "s/.*[uU]0[0-9a-zA-Z]* \([^ ]*\)\/.*/\1/p")
    [ -z "$FG" ] && FG=$(dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | sed -n "s/.* \([^ ]*\)\/.*/\1/p")
    echo "$FG" > "$STATE/fg.pkg" 2>/dev/null
    echo "$NOW" > "$STATE/fg.time" 2>/dev/null
  fi
  GAME=0
  case "$FG" in
    com.tencent.tmgp.*|com.tencent.ig*|com.pubg.*|com.miHoYo.*|com.netease.*|com.riotgames.*|com.garena.*|com.activision.*|com.supercell.*|com.epicgames.*|com.dts.freefire*|com.ChillyRoom.*|com.pwrd.*|com.kurogame.*|com.hypergryph.*|com.mojang.*|com.roblox.*) GAME=1 ;;
  esac
  if [ "$GAME" = "1" ] && [ -f "$MODDIR/gamepass" ]; then
    if [ "$(cat "$STATE/game.state" 2>/dev/null)" != "pass:$FG" ]; then echo "pass:$FG" > "$STATE/game.state" 2>/dev/null; log "gamepass: $FG -> 本次不接管，厂商场景调度为准"; fi
    return
  fi
  if [ "$GAME" = "1" ]; then
    YU=$(cat "$STATE/game.yield.until" 2>/dev/null); case "$YU" in ''|*[!0-9]*) YU=0 ;; esac
    if [ "$NOW" != "0" ] && [ "$YU" -gt "$NOW" ]; then
      if [ "$(cat "$STATE/game.state" 2>/dev/null)" != "yield:$FG" ]; then echo "yield:$FG" > "$STATE/game.state" 2>/dev/null; log "game yield: $FG 内自动让路中（还剩 $((YU-NOW))s）"; fi
      return
    fi
    MC=$(grep -o "mode_changes=[0-9]*" "$SYS/diag" 2>/dev/null | head -1 | cut -d= -f2)
    case "$MC" in ''|*[!0-9]*) MC=0 ;; esac
    PM=$(cat "$STATE/mc.last" 2>/dev/null); case "$PM" in ''|*[!0-9]*) PM=$MC ;; esac
    PT=$(cat "$STATE/mc.time" 2>/dev/null); case "$PT" in ''|*[!0-9]*) PT=$NOW ;; esac
    if [ "$NOW" != "0" ] && [ $((NOW - PT)) -ge 60 ]; then
      D=$((MC - PM))
      if [ "$D" -ge 6 ]; then
        echo "$((NOW + 300))" > "$STATE/game.yield.until" 2>/dev/null
        log "game yield: 游戏里 60s 内显示模式被重选 $D 次 -> 自动让路 5 分钟（防 144/0 反复切）"
      fi
      echo "$MC" > "$STATE/mc.last" 2>/dev/null
      echo "$NOW" > "$STATE/mc.time" 2>/dev/null
    fi
    if [ -n "$FG" ] && [ "$(cat "$STATE/game.state" 2>/dev/null)" != "game:$FG" ]; then echo "game:$FG" > "$STATE/game.state" 2>/dev/null; log "game: $FG 在前台（按钉档请求你选的档位；异常会自动让路）"; fi
  elif [ -f "$STATE/game.state" ]; then
    rm -f "$STATE/game.state" 2>/dev/null
    log "game: 游戏已退出 -> 恢复常规接管"
  fi
  # v7.4.4：用户改过档位就把“失败计数”清零，允许重新尝试
  LR=$(cat "$STATE/last.rate" 2>/dev/null)
  if [ "$LR" != "$RATE" ]; then
    echo "$RATE" > "$STATE/last.rate" 2>/dev/null
    rm -f "$STATE/fight.count" "$STATE/fight.last" 2>/dev/null
  fi
  LIVE=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  HOP=$(grep -o 'hopping=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  # 7.5.16（新系统上暴露的真 bug）：面板超频档（mode165=150/165）生效时，面板本来就该跑 150/165，
  # 而这一段以前只认 WANT=144 —— 于是超频档好好跑着、模块却认为 144 被拉走，每轮都去抢 144，
  # 每轮记一次失败，3 次后退避 5 分钟，表现就是 150/165 与 144 来回跳。
  CHK="${WANT}"
  if [ "${HIGH}" != "144" ]; then
    HC=$(cat "${SYS}/mode165" 2>/dev/null | tr -cd '0-9')
    case "${HC}" in ''|*[!0-9]*) HC=144 ;; esac
    [ "${HC}" = "${HIGH}" ] && CHK="${HIGH}"
  fi
  NEED=0
  [ "${LIVE}" != "${CHK}" ] && NEED=1
  # 7.5.11（审计 B2）：WANT 现在恒等于框架档位帧率，150/165 那一支永远不会命中，去掉。
  [ "$CHK" = "144" ] && [ "$HOP" != "1" ] && NEED=1
  if [ "$NEED" = "1" ]; then
    # v7.4.4 退避：连续 3 次都切不到目标档 -> 5 分钟内不再尝试
    #（这就是“每几秒抢一次档”导致频闪的止血阀）
    N=$(cat "$STATE/fight.count" 2>/dev/null); case "$N" in ''|*[!0-9]*) N=0 ;; esac
    T=$(cat "$STATE/fight.last" 2>/dev/null);  case "$T" in ''|*[!0-9]*) T=0 ;; esac
    NOW=$(date +%s 2>/dev/null);               case "$NOW" in ''|*[!0-9]*) NOW=0 ;; esac
    if [ "$N" -ge 3 ] && [ "$NOW" -gt 0 ] && [ $((NOW - T)) -lt 300 ]; then
      return
    fi
    MID=$(mode_id_for "${RATE}")
    if [ -z "$MID" ]; then
      log "sync: 内核模式表与框架不同步，本轮不切档（等 HWC 重载完成）"
      return
    fi
    # 7.5.14（深度解析结论）：先"直接设定模式"。不清零，就不会先掉回厂商的全局默认档
    #（本机 defaultRateId 第 4 位是 3 = 120，清一次就闪一次 120）。只有直接设定确实没生效，
    # 才做一次"清零 -> 重选"兜底 —— 这样游戏里不会被我们自己每轮都闪一下。
    service call SurfaceFlinger 1035 i32 "${MID}" >/dev/null 2>&1
    sleep 1
    LIVE2=$(grep -o 'active_fps=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
    HOP2=$(grep -o 'hopping=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
    if ! { [ "${LIVE2}" = "${WANT}" ] && { [ "${WANT}" != "144" ] || [ "${HOP2}" = "1" ]; }; }; then
      log "sync: 直接设定未生效（now=${LIVE2}Hz/hop${HOP2}）-> 做一次清零重选兜底"
      service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
      sleep 1
      service call SurfaceFlinger 1035 i32 "${MID}" >/dev/null 2>&1
      sleep 1
      LIVE2=$(grep -o 'active_fps=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
      HOP2=$(grep -o 'hopping=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
    fi
    LIVE2=$(grep -o 'active_fps=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
    HOP2=$(grep -o 'hopping=[0-9-]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
    log "sync: rate=${RATE} want=${WANT}Hz was=${LIVE}Hz/hop${HOP} -> mode id ${MID} now=${LIVE2}Hz/hop${HOP2}"
    # 7.5.13（游戏里 144<->120 反复的根因修复）：
    #   原来"切上去当场算成功、立刻把失败计数清零" —— 于是"厂商几秒后又把 120 拉回来、模块再切一次"
    #   这种拉锯永远攒不满 3 次失败，7.4.4 就写好的退避阀形同不存在，画面就一直来回跳。
    #   现在改成等 10 秒再判：10 秒后仍在目标档才算成功。
    # 8.0.5：把"10 秒后复核"放到**后台**。它只读状态、记失败计数，不切档；
    #   放在前台会把主循环堵 10 秒，用户切下一档就得排队等（实测 120→90 要 7 秒、60→144 要 15 秒）。
    (
      sleep 10
      LIVE3=$(grep -o 'active_fps=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
      HOP3=$(grep -o 'hopping=[0-9-]*' "${SYS}/status" 2>/dev/null | head -1 | cut -d= -f2)
      if [ "${LIVE3}" = "${CHK}" ] && { [ "${CHK}" != "144" ] || [ "${HOP3}" = "1" ]; }; then
        rm -f "${STATE}/fight.count" "${STATE}/fight.last" 2>/dev/null
      else
        FN=$((N + 1))
        echo "${FN}" > "${STATE}/fight.count" 2>/dev/null
        echo "${NOW}" > "${STATE}/fight.last" 2>/dev/null
        log "sync: 10 秒后又被拉回（now=${LIVE3}Hz/hop${HOP3}，前台=${FG}）-> 记一次失败 ${FN}/3"
        [ "${FN}" -ge 3 ] && log "切换连续失败 3 次 -> 退避 5 分钟，不再反复抢档"
      fi
    ) >/dev/null 2>&1 &
  fi
}

(
  i=0
  while [ $i -lt 90 ]; do
    [ "$(getprop sys.boot_completed)" = "1" ] && break
    sleep 2; i=$((i+1))
  done
  sleep 10
  _VER=$(grep -m1 '^version=' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
  log "refresh control v${_VER:-unknown} up (kernel $(uname -r), ko=${KO:-none})"
  # 7.5.2 开机自检（防"花屏后强制重启 -> 开机又花屏"的死循环）：
  #   如果上一次开机应用了超频档、而这次开机距离它不到 3 分钟，判定该档在这块屏上不可用 ——
  #   回退 144、清掉设置页的键、并把它从"已确认"列表里去掉。
  BT=$(cat "$STATE/highrate.boot.try" 2>/dev/null | tr -cd '0-9')
  if [ -n "$BT" ]; then
    BN=$(date +%s 2>/dev/null); case "$BN" in ''|*[!0-9]*) BN=0 ;; esac
    BAD=$(cat "$STATE/highrate.boot.rate" 2>/dev/null | tr -cd '0-9')
    case "$BAD" in 145) ;; *) BAD=165 ;; esac
    # 8.0.1：用户已经点过「确认保留」（trial_until=0 且 trusted 里含该档）时，
    # 正常重启不该被当成"崩溃"判废 —— 否则每次重启都丢确认，用户就要反复点确认。
    _TR=$(settings get secure plf110_high_trial_until 2>/dev/null | tr -cd '0-9')
    _TBC=$(settings get secure plf110_high_trusted 2>/dev/null | tr -d ' ')
    _CONFIRMED=0
    [ -n "$_TR" ] && [ "$_TR" = "0" ] && [ -n "$_TBC" ] && echo "$_TBC" | grep -q "$BAD" && _CONFIRMED=1
    if [ "$BN" -gt 0 ] && [ $((BN - BT)) -lt 180 ] && [ "$_CONFIRMED" = "0" ]; then
      echo 144 > "$SYS/mode165" 2>/dev/null
      force_reselect
      settings put secure plf110_high_rate 144 2>/dev/null
      settings put secure plf110_high_trial_until 0 2>/dev/null
      settings put secure plf110_high_applied 144 2>/dev/null
      TB=$(settings get secure plf110_high_trusted 2>/dev/null | tr -d ' ')
      NEW=$(printf '%s\n' "$TB" | tr ',' '\n' | grep -v "^$BAD$" | tr '\n' ',' | sed 's/,$//')
      settings put secure plf110_high_trusted "$NEW" 2>/dev/null
      log "highrate: 上次应用 $BAD Hz 后 3 分钟内又重启 -> 判定不可用，已回退 144 并取消它的确认"
    fi
    rm -f "$STATE/highrate.boot.try" "$STATE/highrate.boot.rate" 2>/dev/null
  fi
  : > "$STATE/highrate.boot.armed" 2>/dev/null
  # 7.5.3：动效限帧补丁（可选；模块目录出现 dynframe 标记时，每次开机自动重打一次）
  [ -f "$MODDIR/dynframe" ] && sh "$MODDIR/dynframe.sh" auto >/dev/null 2>&1
  # 7.4.13：把模块自带的工具脚本铺到 /sdcard/Download/PLF110-工具/（MT管理器长按即可执行，不用打命令）
  VC=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" 2>/dev/null)
  if [ -d /sdcard/Download ] && [ "$(cat "$STATE/tools.version" 2>/dev/null)" != "$VC" ]; then
    TD=/sdcard/Download/PLF110-工具
    mkdir -p "$TD" 2>/dev/null
    cp -f "$MODDIR/diagnose.sh" "$TD/1-一键诊断.sh" 2>/dev/null
    cp -f "$MODDIR/motion_test.sh" "$TD/2-动静对比.sh" 2>/dev/null
    cp -f "$MODDIR/pin_on.sh" "$TD/3-开启钉档.sh" 2>/dev/null
    cp -f "$MODDIR/pin_off.sh" "$TD/4-关闭钉档.sh" 2>/dev/null
    cp -f "$MODDIR/game_fps_check.sh" "$TD/5-游戏帧率核对.sh" 2>/dev/null
    cp -f "$MODDIR/locate.sh" "$TD/6-抢档定位.sh" 2>/dev/null
    cp -f "$MODDIR/vrr_info.sh" "$TD/7-取VRR配置.sh" 2>/dev/null
    cp -f "$MODDIR/game_zero_diag.sh" "$TD/8-游戏掉零诊断.sh" 2>/dev/null
    cp -f "$MODDIR/game_pass_on.sh" "$TD/9-游戏不接管.sh" 2>/dev/null
    cp -f "$MODDIR/game_pass_off.sh" "$TD/10-恢复游戏接管.sh" 2>/dev/null
    cp -f "$MODDIR/status_now.sh" "$TD/11-看当前状态.sh" 2>/dev/null
    # 8.0.3：150/165 已确认不可用（面板 DDIC 无对应 profile，实测花屏），不再铺设
    cp -f "$MODDIR/hr_keep.sh" "$TD/14-确认保留高频档.sh" 2>/dev/null
    cp -f "$MODDIR/hr_back144.sh" "$TD/15-回到144Hz.sh" 2>/dev/null
    cp -f "$MODDIR/df_on.sh" "$TD/16-关掉动效限帧.sh" 2>/dev/null
    cp -f "$MODDIR/df_off.sh" "$TD/17-恢复动效限帧.sh" 2>/dev/null
    cp -f "$MODDIR/dynframe.sh" "$TD/18-动效限帧详细状态.sh" 2>/dev/null
    chmod 0755 "$TD"/*.sh 2>/dev/null
    printf '%s\n' \
      '这些脚本：MT管理器里长按 → 执行（会自己申请 root），不用打命令。' \
      '1-一键诊断.sh      出错时先跑它，把 /sdcard/Download/PLF110-诊断报告.txt 发给作者' \
      '2-动静对比.sh      20 秒动/静帧率对比（确认是否“静止降频”）' \
      '3-开启钉档.sh      把爱抢档的应用/系统窗口钉在你选的档位（本版默认已开）' \
      '4-关闭钉档.sh      关闭钉档' \
      '5-游戏帧率核对.sh  游戏内核对“面板真实帧率 vs 游戏自报帧率”' \
      '6-抢档定位.sh      36 秒采样：帧率 + 前台应用' \
      '7-取VRR配置.sh     抓厂商“触摸空闲降频”的配置文件（排查静止掉档时用）' \
      '8-游戏掉零诊断.sh  游戏里“144 掉到 0”专用：60 秒逐秒记录面板帧率 + 帧间隔直方图/丢帧数，末尾自动给结论' \
      '9-游戏不接管.sh    游戏里不接管刷新率，完全交还厂商调度（更省电，144 可能变成 120）' \
      '10-恢复游戏接管.sh 恢复默认：游戏里也按你选的档位跑（144 档就是 144）' \
      '11-看当前状态.sh   把当前档位/钉档/游戏让路/面板帧率整理到 Download' \
      '14-确认保留高频档.sh 画面正常时执行，取消自动回退（重启后仍生效）' \
      '15-回到144Hz.sh    立刻回到安全档 144Hz' \
      '16-关掉动效限帧.sh 关掉「动画/滑动/输入法/弹窗时把帧率压到 120」的厂商特性（144 更稳，可还原）' \
      '17-恢复动效限帧.sh 还原成厂商默认（动画时压到 120）' \
      '18-动效限帧详细状态.sh 看动效帧率配置的两份文件/版本/温控阈值/生效情况' \
      > "$TD/说明.txt" 2>/dev/null
    echo "$VC" > "$STATE/tools.version" 2>/dev/null
    log "tools: 已铺到 $TD (vc=$VC)"
  fi
  ONESHOT=0
  while true; do
    apply
    # 一次性补救：kallsyms 在 post-fs-data 阶段还没就绪时，模块会带着内建表加载；
    # 这里在系统起来后重新推一次候选，直接写进模块参数触发重新校验。
    if [ "$ONESHOT" = "0" ]; then
      ONESHOT=1
      if [ -w "$SYS/panel_flavors" ] && grep -q 'verified=0' "$SYS/status" 2>/dev/null; then
        NEW="$(sh "$MODDIR/panel_adapt.sh" 2>/dev/null | head -n 1 | sed 's/^panel_flavors=//' | tr -cd 'a-fA-F0-9,;')"
        if [ -n "$NEW" ]; then
          echo "$NEW" > "$SYS/panel_flavors" 2>/dev/null && log "runtime panel_flavors -> $NEW"
        fi
      fi
    fi
    # 7.5.6：用户刚点选高频档（144 档下 意图 != 内核当前值）时加快轮询，1 秒内到位
    W=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
    case "$W" in 145) ;; *) W=144 ;; esac
    C=$(cat "$SYS/mode165" 2>/dev/null | tr -cd '0-9')
    R2=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null | tr -cd '0-9')
    # 8.0.5：档位设置一变就 1 秒轮询（最多 1 秒就响应），稳定后回到 3 秒
    R3=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null | tr -cd '0-9')
    LR3=$(cat "$STATE/last.rate" 2>/dev/null)
    if [ "$R3" != "$LR3" ] || { [ "$R2" = "4" ] && [ "$W" != "$C" ]; }; then sleep 1; else sleep 3; fi
  done
) &
echo $! > "$LOCK" 2>/dev/null
exit 0
