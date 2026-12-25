#!/system/bin/sh
# pick.sh <选项名>  —— 在 设置>显示与亮度>屏幕刷新率 里选择选项
T="$1"
P=/sys/module/plf110_144_mode/parameters
tap_node() { # file text minY -> "x y"
  F="$1"; TXT="$2"; MIN="$3"
  sed 's/<node/\n<node/g' "$F" 2>/dev/null | grep "text=\"$TXT\"" | while IFS= read -r line; do
    N=$(echo "$line" | grep -o 'bounds="[^"]*"' | sed 's/[^0-9]/ /g')
    set -- $N
    [ -z "$1" ] && continue
    if [ "$2" -gt "$MIN" ]; then
      echo "$(( ($1+$3)/2 )) $(( ($2+$4)/2 ))"
      break
    fi
  done
}
am start -a android.settings.DISPLAY_SETTINGS >/dev/null 2>&1
sleep 3
uiautomator dump /sdcard/p.xml >/dev/null 2>&1
R=$(tap_node /sdcard/p.xml "屏幕刷新率" 400)
set -- $R
echo "row 屏幕刷新率 @ $1,$2"
input tap $1 $2
sleep 4
uiautomator dump /sdcard/q.xml >/dev/null 2>&1
R2=$(tap_node /sdcard/q.xml "$T" 1150)
set -- $R2
echo "option $T @ $1,$2"
input tap $1 $2
sleep 5
echo "setting=$(settings get secure oplus_customize_screen_refresh_rate) ehe=$(settings get secure extreme_high_enable) retime=$(cat $P/retime) | $(grep -o 'data_rate=[0-9]* d_rate=0 hopping=[0-9]* active_fps=[0-9]*' $P/status | head -1) | $(grep -o 'mode=[0-9]*Hz' $P/diag | head -1)"
