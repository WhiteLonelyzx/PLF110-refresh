#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
tapText() {
  uiautomator dump /sdcard/t.xml >/dev/null 2>&1
  LINE=$(sed 's/<node/\n<node/g' /sdcard/t.xml | grep "text=\"$1\"" | head -1)
  [ -z "$LINE" ] && { echo "  not found: $1"; return 1; }
  N=$(echo "$LINE" | grep -o 'bounds="[^"]*"' | sed 's/[^0-9]/ /g'); set -- $N
  input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 ))
  sleep 5
}
for opt in "60 Hz" "90 Hz" "120 Hz" "144 Hz"; do
  tapText "$opt"
  printf "tap %-7s -> setting=%s  panel=%s  SF=%s
" "$opt"     "$(settings get secure oplus_customize_screen_refresh_rate)"     "$(grep -o 'active_fps=[0-9]*' $P/status | head -1)"     "$(timeout 12 dumpsys SurfaceFlinger 2>/dev/null | grep -m1 -o 'vsyncRate=[0-9.]* Hz')"
done
