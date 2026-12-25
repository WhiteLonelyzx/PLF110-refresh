#!/system/bin/sh
# PLF110 刷新率切换：setrate.sh <0|1|2|3|4>
#   0 = 智能切换(本机映射到 120Hz)   1 = 90Hz   2 = 60Hz   3 = 120Hz   4 = 144Hz
# 说明：写入的是厂家 Settings 自己的键 oplus_customize_screen_refresh_rate，
#       所以【设置 > 显示与亮度 > 屏幕刷新率】里的选项与之同步。
P=/sys/module/plf110_144_mode/parameters
IDX="$1"
case "$IDX" in
  0|1|2|3|4) ;;
  *) echo "usage: setrate.sh 0|1|2|3|4"; exit 1 ;;
esac
case "$IDX" in
  1) MID=2; LABEL="90Hz" ;;
  2) MID=3; LABEL="60Hz" ;;
  3) MID=0; LABEL="120Hz" ;;
  4) MID=1; LABEL="144Hz" ;;
  *) MID=0; LABEL="智能切换(120Hz)" ;;
esac
settings put secure oplus_customize_screen_refresh_rate "$IDX"
if [ "$IDX" = "4" ]; then
  settings put secure extreme_high_enable 1
else
  settings put secure extreme_high_enable 0
fi
[ -e "$P/retime" ] && echo 0 > "$P/retime" 2>/dev/null
service call SurfaceFlinger 1035 i32 "$MID" >/dev/null 2>&1
sleep 2
echo "刷新率 -> $LABEL"
grep -o 'active_fps=[0-9]*' "$P/status" 2>/dev/null | head -1
