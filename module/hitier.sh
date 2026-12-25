#!/system/bin/sh
# v8.0 第 4 步：145 / 160 / 165 高频档选择器（新路）
#   hitier.sh 144        回到 144（高频档留在模式表里，随时可以再切回去）
#   hitier.sh 145          选 145 档（自动打开 hi_enable / 持久化意图）
#   （150/160/165 已移除：面板 DDIC 无对应 profile，实测花屏）
#   hitier.sh off        回到 144 并彻底关闭高频（摘掉注入的模式，恢复 v7.6.1 表）
#   hitier.sh status     只打印现状
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh

[ -e "$P/hi_enable" ] || { echo "模块未加载，或这不是 v8.0 的 ko"; exit 1; }

sf_block() { dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}'; }
sf_count() { sf_block | grep -cE '^ +\{id=[0-9]+,'; }
sf_id_for_fps() { sf_block | grep -E '^ +\{id=[0-9]+,' | grep -E "vsyncRate=$1\.0" | head -n 1 | sed -n 's/.*{id=\([0-9][0-9]*\),.*/\1/p'; }
kavail() { grep -o 'avail=[0-9]*' "$P/status" 2>/dev/null | head -1 | cut -d= -f2; }
afps() { grep -o 'active_fps=[0-9-]*' "$P/status" 2>/dev/null | head -1 | cut -d= -f2; }
eff() { grep -o 'effective refresh ~[0-9]*' "$P/diag" 2>/dev/null | head -1 | grep -o '[0-9]*'; }
hien() { cat "$P/hi_enable" 2>/dev/null | tr -cd '0-9'; }

show() {
  echo "  hi_enable=$(hien)  hi.pref=$(cat $S/hi.pref 2>/dev/null)  avail=$(kavail)  SF=$(sf_count)"
  echo "  active_fps=$(afps)  effective≈$(eff)Hz  意图=$(settings get secure plf110_high_rate 2>/dev/null)"
  grep -E '^hi modes:' "$P/diag" 2>/dev/null
}

select_id() {  # 先清成默认再设目标，保证重新走一遍 param_set
  service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
  sleep 1
  service call SurfaceFlinger 1035 i32 "$1" >/dev/null 2>&1
}

wait_sync() {  # 在内核表与框架表条数一致前，不切（否则可能选到相邻档）
  n=0
  while [ $n -lt 12 ]; do
    K=$(kavail); F=$(sf_count)
    [ -n "$K" ] && [ "$K" = "$F" ] && return 0
    sleep 1; n=$((n+1))
  done
  return 1
}

go144() {
  rm -f "$S/hi.test" 2>/dev/null
  wait_sync || { echo "模式表与框架不同步，稍后再试"; return 1; }
  MID=$(sf_id_for_fps 144)
  [ -n "$MID" ] || { echo "找不到 144 的模式 id"; return 1; }
  select_id "$MID"
  sleep 2
  settings put secure plf110_high_rate 144 >/dev/null 2>&1
  echo "已切到 144Hz（active_fps=$(afps)）"
}

case "$1" in
  status) show; exit 0 ;;
  off)
    go144 || exit 1
    echo 0 > "$S/hi.pref" 2>/dev/null
    echo 0 > "$P/hi_enable" 2>/dev/null
    sleep 2
    echo "高频已关闭（hi_enable=$(hien)）：注入的模式会被摘掉，框架表回到 5 条"
    show
    exit 0 ;;
  144) go144; show; exit 0 ;;
  145) ;;
  *) echo "用法: hitier.sh 144|145|off|status"; exit 2 ;;
esac

T="$1"
# 人工测试期间让 service.sh 的同步循环停手（否则它会把我们抢回 144）
: > "$S/hi.test" 2>/dev/null
echo 1 > "$S/hi.pref" 2>/dev/null
[ "$(hien)" = "1" ] || echo 1 > "$P/hi_enable" 2>/dev/null
wait_sync || { echo "模式表与框架不同步（内核 $(kavail) / 框架 $(sf_count)），先别切"; show; exit 1; }
MID=$(sf_id_for_fps "$T")
[ -n "$MID" ] || { echo "框架表里没有 $T Hz（avail=$(kavail)）"; show; exit 1; }
echo "切到 $T Hz（模式 id $MID）"
select_id "$MID"
sleep 2
if [ "$(afps)" = "$T" ]; then
  settings put secure plf110_high_rate "$T" >/dev/null 2>&1
  echo "$T Hz 已生效：active_fps=$(afps) effective≈$(eff)Hz"
  show
  exit 0
fi
echo "$T Hz 没切上去（active_fps=$(afps)）-> 回退 144"
go144 >/dev/null 2>&1
show
exit 1
