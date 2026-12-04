#!/bin/sh
set -e
T="$1"
MODDIR="$T/mod"
STATE="$T/state"
LOG="$STATE/autoload.log"
mkdir -p "$STATE"
log() { echo "$(date '+%H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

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



