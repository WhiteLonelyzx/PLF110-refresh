#!/system/bin/sh
# 每次点按“执行”按钮：循环切换 智能切换 -> 90 -> 60 -> 120 -> 144 -> 智能切换
MODDIR=${0%/*}
CUR=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)
case "$CUR" in
  0) NEXT=1 ;;
  1) NEXT=2 ;;
  2) NEXT=3 ;;
  3) NEXT=4 ;;
  4) NEXT=0 ;;
  *) NEXT=4 ;;
esac
sh "$MODDIR/setrate.sh" "$NEXT"
