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

# 2) 同 KMI 前缀回退（v7.x 起的"多固件自适应"）：默认**开启**。
#    换了一个我们没有专门编过的内核（但同 KMI，如 6.1.157-android14-11）时，
#    先尝试最接近的那份 ko：
#      · 同一 KMI 下符号 CRC 通常一致；
#      · 模块加载后还会用面板偏移自检（panel_flavors）交叉校验，不匹配就只读不写；
#      · 若 CRC/vermagic 不符，insmod 会失败 -> post-fs-data 记 unsupported，系统保持原样。
#    想严格只认精确匹配：创建 /data/adb/plf110_refresh/strict_ko 标记。
if [ -f "$STATE/strict_ko" ]; then
  exit 1
fi
case "$KREL" in
  *-o-g*) KMI="${KREL%%-o-g*}" ;;
  *)      KMI="$KREL" ;;
esac
BEST=""
BESTN=0
if [ -d "$KODIR" ]; then
  for d in "$KODIR"/*/; do
    [ -d "$d" ] || continue
    [ -f "$d$NAME" ] || continue
    b="${d%/}"; b="${b##*/}"
    case "$b" in *-legacy*) continue ;; esac
    n=$(printf '%s\n%s\n' "$b" "$KMI" | awk 'NR==1{a=$0;next}{b=$0} END{c=0;for(i=1;i<=length(a)&&i<=length(b);i++){if(substr(a,i,1)!=substr(b,i,1))break;c=i}print c+0}')
    case "$n" in ''|*[!0-9]*) n=0 ;; esac
    if [ "$n" -gt "$BESTN" ]; then
      BESTN=$n
      BEST="$d$NAME"
    fi
  done
fi
# 至少要 "6.1.157-" 这种长度（8 字符）的公共前缀，避免乱配
if [ -n "$BEST" ] && [ "$BESTN" -ge 8 ]; then
  echo "$BEST"
  exit 0
fi
exit 1
