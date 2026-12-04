#!/system/bin/sh
# 按当前内核版本挑出对应的 .ko —— 多内核 / 多系统版本支持
#   · ko/<完整内核版本>/PLF110_144_Mode.ko   精确匹配（最稳）
#   · 同 KMI 前缀（如 6.1.134-android14-11）也可用：同一 KMI 下符号 CRC 通常一致，
#     且本模块加载后会自行校验面板结构，不匹配就只读不写（不会乱改显示）
#   · 想强制指定：把路径写进 /data/adb/plf110_refresh/ko_override
# 用法：sh resolve_ko.sh   → 打印选中的 .ko 路径；匹配不到则无输出、返回 1
MODDIR="${KO_MODDIR:-/data/adb/modules/plf110_refresh}"
STATE=/data/adb/plf110_refresh
KODIR="$MODDIR/ko"
KREL="$(uname -r)"
NAME=PLF110_144_Mode.ko

# 0) 手动指定优先
if [ -f "$STATE/ko_override" ]; then
  O="$(cat "$STATE/ko_override" 2>/dev/null)"
  [ -n "$O" ] && [ -f "$O" ] && { echo "$O"; exit 0; }
fi

# 1) 完整内核版本精确匹配
if [ -f "$KODIR/$KREL/$NAME" ]; then
  echo "$KODIR/$KREL/$NAME"
  exit 0
fi

# 2) 同 KMI 前缀匹配（剥掉 -o-g<hash> 之后的构建号）
case "$KREL" in
  *-o-g*) KMI="${KREL%%-o-g*}" ;;
  *)      KMI="$KREL" ;;
esac
if [ -d "$KODIR" ]; then
  for d in "$KODIR"/*/; do
    [ -d "$d" ] || continue
    b="$(basename "$d")"
    case "$b" in
      "$KMI"*) [ -f "$d$NAME" ] && { echo "$d$NAME"; exit 0; } ;;
    esac
  done
fi
exit 1
