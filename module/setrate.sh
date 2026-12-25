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
# v8.0：注入 145/160/165 后 SF 的 mode id 会漂移，按帧率查；查不到用静态表
case "$IDX" in
  1) FPS=90;  DMID=2; LABEL="90Hz" ;;
  2) FPS=60;  DMID=3; LABEL="60Hz" ;;
  3) FPS=120; DMID=0; LABEL="120Hz" ;;
  4) FPS=144; DMID=1; LABEL="144Hz" ;;
  *) FPS="";  DMID=0; LABEL="智能切换(120Hz)" ;;
esac
MID="$DMID"
if [ -n "$FPS" ]; then
  M=$(dumpsys SurfaceFlinger --displays 2>/dev/null \
    | awk '/^Display /{n++} n>=2{exit} {print}' \
    | grep -E '^ +\{id=[0-9]+,' \
    | grep -E "vsyncRate=${FPS}\.0" | head -n 1 \
    | sed -n 's/.*{id=\([0-9][0-9]*\),.*/\1/p')
  case "$M" in ''|*[!0-9]*) ;; *) MID="$M" ;; esac
fi
settings put secure oplus_customize_screen_refresh_rate "$IDX"
# 同步"真实档位意图"键：APK 选档时会写它，service.sh 看到 intent=4 而框架不是 4 会每轮钉回 144；
# 从 WebUI / 本脚本切到 60/90/120/智能 时不更新它，就会被那一条逻辑抢回 144。
settings put secure plf110_tier_intent "$IDX" 2>/dev/null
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
