#!/system/bin/sh
# PLF110 144Hz 模块 —— 14-确认保留高频档（MT管理器长按 → 执行）
# 用法：刚切到 145Hz（highrate.sh 145 / WebUI）且画面正常时执行本脚本，取消 3 分钟自动回退。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_hr.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_hr.sh ]; then exec su -c "sh /sdcard/Download/_plf110_hr.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
ST=/data/adb/plf110_refresh
if [ -f "$M/use165" ]; then
  rm -f "$ST/highrate.trial" 2>/dev/null
  R=$(cat "$M/use165" 2>/dev/null | tr -cd '0-9')
  case "$R" in 145) ;; *) R=145 ;; esac
  settings put secure plf110_high_rate "$R" 2>/dev/null
  settings put secure plf110_high_trial_until 0 2>/dev/null
  TB=$(settings get secure plf110_high_trusted 2>/dev/null | tr -d ' ')
  case ",$TB," in *",$R,"*) ;; *) settings put secure plf110_high_trusted "$([ -n "$TB" ] && echo "$TB,$R" || echo "$R")" 2>/dev/null ;; esac
  echo "已确认：高频档 $R Hz 保留（重启后仍生效，设置页也会显示已确认）"
else
  echo "当前没有开启高频档。先在 WebUI 点「145 Hz」或执行 highrate.sh 145"
fi
