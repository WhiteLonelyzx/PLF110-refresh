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
  SYS=${SYS:-/sys/module/plf110_144_mode/parameters}
  KAV=$(grep -o 'avail=[0-9]*' "$SYS/status" 2>/dev/null | head -1 | cut -d= -f2)
  case "$KAV" in ''|*[!0-9]*) return 0 ;; esac
  SFN=$(dumpsys SurfaceFlinger --displays 2>/dev/null \
        | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,')
  case "$SFN" in ''|*[!0-9]*) return 0 ;; esac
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

