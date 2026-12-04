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

# --- 8.0.4：模块自备份 + 每次开机完整性核验 ---
#   安装/升级后的第一次开机，把模块文件（脚本 + ko + module.prop）备份到
#   /data/adb/plf110_refresh/backup（在**模块目录之外**，模块目录被别的模块清掉也不会丢）。
#   以后每次开机逐文件比对 MD5：缺了补回、坏了换回。
#   注意：如果整个模块目录都没了，本脚本根本不会执行 —— 那时请刷包恢复，
#   或用备份目录里的文件手动拷回（备份目录仍在 /data/adb/plf110_refresh/backup）。
BACKUP="$STATE/backup"
BI_MAN="$BACKUP/manifest.md5"
BI_VER="$BACKUP/version"
VC_NOW=$(grep -o '^versionCode=.*' "$MODDIR/module.prop" 2>/dev/null | cut -d= -f2)
case "$VC_NOW" in ''|*[!0-9]*) VC_NOW=0 ;; esac
# **构建标识**：每次打包生成的唯一 id（build.id），比 versionCode 可靠得多 ——
# 同一版本号会被反复重编，只用 versionCode 判断时，新包会被旧备份"还原"回旧内容。
BID_NOW=$(cat "$MODDIR/build.id" 2>/dev/null | tr -cd 'a-zA-Z0-9._-')
[ -n "$BID_NOW" ] || BID_NOW="vc:$VC_NOW"

bi_build() {
  rm -rf "$BACKUP" 2>/dev/null
  mkdir -p "$BACKUP" 2>/dev/null || return 0
  # 清单写规范格式 "hash  ./path"：toybox 的 md5sum 输出 "hash  ./f"，
  # 而部分环境（Git bash）会输出 "hash *./f"，直接重定向会让解析器把 '*' 当成路径。
  : > "$BI_MAN" 2>/dev/null
  ( cd "$MODDIR" 2>/dev/null && find . -type f ! -name '*.log' ! -name '*.bak' ) | while read -r f; do
    h=$(md5sum "$MODDIR/$f" 2>/dev/null | cut -d' ' -f1)
    [ -n "$h" ] && echo "$h  $f"
  done >> "$BI_MAN" 2>/dev/null
  ( cd "$MODDIR" 2>/dev/null && tar cf - . 2>/dev/null ) | ( cd "$BACKUP" 2>/dev/null && tar xf - 2>/dev/null )
  # tar 不可用/失败时退回复制（toybox 的 cp 支持 -a）
  if [ ! -f "$BACKUP/module.prop" ]; then
    cp -a "$MODDIR"/. "$BACKUP"/ 2>/dev/null || cp -r "$MODDIR"/. "$BACKUP"/ 2>/dev/null
  fi
  echo "$VC_NOW" > "$BI_VER" 2>/dev/null
  echo "$BID_NOW" > "$BACKUP/build.id" 2>/dev/null
  log "integrity: 已创建模块备份（vc=$VC_NOW，$(wc -l < "$BI_MAN" 2>/dev/null) 个文件）"
}

BID_OLD=$(cat "$BACKUP/build.id" 2>/dev/null | tr -cd 'a-zA-Z0-9._-')
VC_OLD=$(cat "$BI_VER" 2>/dev/null | tr -cd '0-9')
case "$VC_OLD" in ''|*[!0-9]*) VC_OLD=0 ;; esac
if [ ! -s "$BI_MAN" ] || [ "$BID_OLD" != "$BID_NOW" ] || [ "$VC_NOW" != "$VC_OLD" ]; then
  # 换了新包（或第一次跑）：**只重建备份，绝不还原** —— 否则会把新版本覆盖回旧版。
  if [ -n "$BID_OLD" ] && [ "$BID_OLD" != "$BID_NOW" ]; then
    log "integrity: 检测到新包（build.id $BID_OLD -> $BID_NOW），重建备份、跳过还原"
  elif [ "$VC_NOW" != "$VC_OLD" ]; then
    log "integrity: 模块版本与备份不同（vc $VC_OLD -> $VC_NOW，含降级），重建备份、跳过还原"
  fi
  bi_build
else
  BI_FIX=0
  BI_N=0
  BI_DIFF=0
  while read -r sum path; do
    [ -n "$path" ] || continue
    BI_N=$((BI_N + 1))
    rel=$(echo "$path" | sed 's/^\*//; s|^\./||')
    live="$MODDIR/$rel"
    if [ ! -f "$live" ]; then
      if [ -f "$BACKUP/$rel" ]; then
        mkdir -p "$(dirname "$live")" 2>/dev/null
        cp -f "$BACKUP/$rel" "$live" 2>/dev/null && BI_FIX=$((BI_FIX + 1))
      fi
      continue
    fi
    cur=$(md5sum "$live" 2>/dev/null | cut -d' ' -f1)
    if [ -n "$cur" ] && [ "$cur" != "$sum" ]; then
      # **不覆盖非空且内容不同的文件**：它可能是新版本/用户手动改的，
      # 用旧备份覆盖 = 变相回滚。只有"空文件"才当作损坏。
      if [ ! -s "$live" ] && [ -f "$BACKUP/$rel" ]; then
        cp -f "$BACKUP/$rel" "$live" 2>/dev/null && BI_FIX=$((BI_FIX + 1))
      else
        # 脚本类再做一次语法检查：语法都过不了 = 确定损坏 -> 从备份恢复。
        # 语法正常但内容不同 = 可能是新版本/手动改动 -> 保留，不覆盖。
        case "$rel" in
          *.sh)
            if ! sh -n "$live" >/dev/null 2>&1; then
              cp -f "$BACKUP/$rel" "$live" 2>/dev/null && BI_FIX=$((BI_FIX + 1))
              continue
            fi
            ;;
        esac
        BI_DIFF=$((BI_DIFF + 1))
      fi
    fi
  done < "$BI_MAN"
  [ "$BI_FIX" -gt 0 ] && chmod 755 "$MODDIR"/*.sh 2>/dev/null
  if [ "$BI_FIX" -gt 0 ]; then
    log "integrity: 已从备份补回 $BI_FIX 个文件（共 $BI_N 个）"
  elif [ "$BI_DIFF" -gt 0 ]; then
    log "integrity: $BI_DIFF 个文件与备份不一致（非空，保留现状，不覆盖）；$BI_N 个已检查"
  else
    log "integrity: OK（$BI_N 个文件校验通过）"
  fi
fi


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

# 8.0.3 审查修复：老内核的 ko（v7.x）没有 hi_enable 参数，带上去会
#   insmod: invalid parameter -> 整份模块加载失败（连 144 都没了）。
# 统一用 load_ko：先带 hi_enable 试，失败再不带参数重试一次。
load_ko() {
  # $1 = 额外参数（如 "dry_run=1"）
  if [ -n "$HIARG" ]; then
    insmod "$KO" $ARGS $HIARG $1 2>>"$LOG" && return 0
    log "insmod(hi_enable) failed -> retry without it (old ko?)"
    insmod "$KO" $ARGS $1 2>>"$LOG" && { log "hi: 老 ko 不接受 hi_enable，已按老方案加载"; HIARG=""; return 0; }
    return 1
  fi
  insmod "$KO" $ARGS $1 2>>"$LOG"
}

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
  load_ko dry_run=1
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
  load_ko dry_run=1 && exit 0
else
  load_ko "" && exit 0
fi

# 兜底：DRM 栈还没就绪时最多重试 30 秒
(
  i=0
  while [ $i -lt 15 ]; do
    sleep 2
    if [ "$DRY_RUN" = "1" ]; then
      load_ko dry_run=1 && break
    else
      load_ko "" && break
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
