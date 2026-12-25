#!/system/bin/sh
# KernelSU / Magisk 安装时执行（customize.sh）
#   1) 检查已安装模块的版本 / 功能版本；**降级安装要确认**（20 秒内按音量-）；
#   2) 不管新旧，每次安装都把本包备份到 /data/adb/plf110_refresh/backup；
#   3) 旧模块目录存在时直接覆盖，并清掉已知的历史遗留脚本；
#   4) 老版本可能根本没有备份目录 -> 这里创建并填充。

MODPATH=${MODPATH:-/data/adb/modules_update/plf110_refresh}
STATE=${PLF110_STATE:-/data/adb/plf110_refresh}
BACKUP="$STATE/backup"
LOG="$STATE/install.log"
CUR=${PLF110_CUR:-/data/adb/modules/plf110_refresh}
mkdir -p "$STATE" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') customize: $*" >> "$LOG" 2>/dev/null; }
say() { echo "$*"; log "$*"; }

getvc() {
  v=$(grep -o '^versionCode=.*' "$1/module.prop" 2>/dev/null | cut -d= -f2)
  case "$v" in ''|*[!0-9]*) v=0 ;; esac
  echo "$v"
}
getver() { grep -o '^version=.*' "$1/module.prop" 2>/dev/null | cut -d= -f2; }
getfeat() {
  f=$(cat "$1/feat" 2>/dev/null | tr -cd '0-9')
  case "$f" in ''|*[!0-9]*) f=0 ;; esac
  echo "$f"
}

NEW_VC=$(getvc "$MODPATH"); NEW_VER=$(getver "$MODPATH"); NEW_FEAT=$(getfeat "$MODPATH")
BID=$(cat "$MODPATH/build.id" 2>/dev/null | tr -cd 'a-zA-Z0-9._-')
[ -n "$BID" ] || BID="vc:$NEW_VC"

CUR_VC=0; CUR_VER=""; CUR_FEAT=0
if [ -f "$CUR/module.prop" ]; then
  CUR_VC=$(getvc "$CUR"); CUR_VER=$(getver "$CUR"); CUR_FEAT=$(getfeat "$CUR")
  say "检测到已安装模块：v$CUR_VER（vc=$CUR_VC，feat=$CUR_FEAT）-> 本次安装 v$NEW_VER（vc=$NEW_VC，feat=$NEW_FEAT）"
else
  say "未检测到已安装模块（全新安装）v$NEW_VER"
fi

# ---- 降级确认 ----
DOWN=0
[ "$CUR_VC" -gt 0 ] && [ "$NEW_VC" -lt "$CUR_VC" ] && DOWN=1
[ "$CUR_FEAT" -gt 0 ] && [ "$NEW_FEAT" -gt 0 ] && [ "$NEW_FEAT" -lt "$CUR_FEAT" ] && DOWN=1
if [ "$DOWN" = "1" ]; then
  if [ -f "$STATE/allow_downgrade" ]; then
    say "检测到降级，但 allow_downgrade 标记存在 -> 继续安装"
  else
    say "【警告】这是降级安装：已装 v$CUR_VER（vc=$CUR_VC）> 本次 v$NEW_VER（vc=$NEW_VC）"
    SECS=${PLF110_CONFIRM_SECS:-20}
    say "请在 $SECS 秒内选择："
    say "  · 按【音量-】= 继续降级安装"
    say "  · 按【音量+】= 取消（不刷）"
    say "  · 不按任何键  = 取消（不刷）"
    OK=0
    RES=0
    if command -v getevent >/dev/null 2>&1; then
      EV=/data/local/tmp/.plf110_ev
      : > "$EV" 2>/dev/null
      getevent -l > "$EV" 2>/dev/null &
      GP=$!
      T=0
      while [ "$T" -lt "$SECS" ]; do
        sleep 1
        T=$((T + 1))
        if grep -q "VOLUMEDOWN" "$EV" 2>/dev/null; then RES=1; break; fi
        if grep -q "VOLUMEUP" "$EV" 2>/dev/null; then RES=2; break; fi
        say "  还剩 $((SECS - T)) 秒…"
      done
      kill "$GP" 2>/dev/null
      rm -f "$EV" 2>/dev/null
    else
      say "  （本机没有 getevent，无法检测按键 -> 按超时处理）"
    fi
    case "$RES" in
      1) say "已按【音量-】-> 继续降级安装" ;;
      2) say "已按【音量+】-> 取消安装（未做任何改动）"; exit 1 ;;
      *) say "超时未按键 -> 取消安装（未做任何改动）。若确实要降级：先创建 $STATE/allow_downgrade 再刷。"; exit 1 ;;
    esac
  fi
fi

# ---- 覆盖旧模块：清掉已知历史遗留（只在本模块目录内）----
if [ -d "$CUR" ]; then
  for f in 12-试150Hz.sh 13-试165Hz.sh hr_try150.sh hr_try165.sh setrate.sh.bak; do
    [ -f "$CUR/$f" ] && rm -f "$CUR/$f" 2>/dev/null && log "清理历史遗留: $f"
  done
fi

# ---- 备份（不管新旧都更新）----
rm -rf "$BACKUP" 2>/dev/null
mkdir -p "$BACKUP" 2>/dev/null
if [ ! -d "$BACKUP" ]; then
  say "备份目录创建失败，跳过备份（开机时会重建）"
  exit 0
fi
( cd "$MODPATH" 2>/dev/null && tar cf - . 2>/dev/null ) | ( cd "$BACKUP" 2>/dev/null && tar xf - 2>/dev/null )
if [ ! -f "$BACKUP/module.prop" ]; then
  cp -a "$MODPATH"/. "$BACKUP"/ 2>/dev/null || cp -r "$MODPATH"/. "$BACKUP"/ 2>/dev/null
fi
: > "$BACKUP/manifest.md5" 2>/dev/null
( cd "$MODPATH" 2>/dev/null && find . -type f ! -name '*.log' ! -name '*.bak' ) | while read -r f; do
  h=$(md5sum "$MODPATH/$f" 2>/dev/null | cut -d' ' -f1)
  [ -n "$h" ] && echo "$h  $f"
done >> "$BACKUP/manifest.md5" 2>/dev/null
echo "$NEW_VC" > "$BACKUP/version" 2>/dev/null
echo "$BID" > "$BACKUP/build.id" 2>/dev/null
chmod 755 "$BACKUP"/*.sh 2>/dev/null
N=$(wc -l < "$BACKUP/manifest.md5" 2>/dev/null)
say "备份已更新（vc=$NEW_VC，build.id=$BID，$N 个文件）"
exit 0
