#!/system/bin/sh
# PLF110 144Hz 模块 —— 高频档切换（面板超频，默认 144 安全档）
#   highrate.sh 144            回到 144Hz
#   highrate.sh 150 [--trial]  切 150Hz（先试这个，好屏幕才稳）
#   highrate.sh 165 [--trial]  切 165Hz（体质特别好的屏幕才行）
#   highrate.sh 165 --keep     永久保留（重启后仍生效）
# --trial（默认）：写入后 180 秒内没有执行"13-确认保留"就自动回退 144，防止花屏后看不清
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
S=/sys/module/plf110_144_mode/parameters
R="$1"
MODE="$2"

case "$R" in
  144|145|150|165) ;;
  *) echo "用法：highrate.sh 144|145|150|165 [--trial|--keep]"; exit 1 ;;
esac
if [ ! -w "$S/mode165" ]; then
  echo "内核模块没在跑（$S/mode165 不可写）。先确认模块已刷入并重启过。"
  exit 1
fi

if [ "$R" = "144" ]; then
  rm -f "$M/use165" "$ST/highrate.trial" 2>/dev/null
  settings put secure plf110_high_rate 144 2>/dev/null
  settings put secure plf110_high_trial_until 0 2>/dev/null
  sleep 2
  echo "已回到 144Hz（安全档；这条不用确认）"
  grep -o 'active_fps=[0-9]*' "$S/status" 2>/dev/null | head -1
  exit 0
fi

# 7.5.8：不直接写 mode165 —— 只写"意图"，由模块去写 mode165 并强制框架重选模式
#（直接写会变成"链路已改、面板没重选"，画面时序不一致就是花屏）
# 7.5.11（审计 C5）：模块循环没在跑时（被杀/还没重启过），点了不会有反应，明确提示
P=$(cat "$ST/loop.pid" 2>/dev/null)
if [ -z "$P" ] || [ ! -d "/proc/$P" ]; then
  echo "注意：模块的后台循环没在跑（pid=$P）—— 切换不会生效，先重启手机或重新启用模块。"
fi

echo "$R" > "$M/use165" 2>/dev/null
NOW=$(date +%s 2>/dev/null); case "$NOW" in ''|*[!0-9]*) NOW=0 ;; esac

settings put secure plf110_high_rate "$R" 2>/dev/null
if [ "$MODE" = "--keep" ] || [ "$MODE" = "keep" ]; then
  rm -f "$ST/highrate.trial" 2>/dev/null
  settings put secure plf110_high_trial_until 0 2>/dev/null
  TB=$(settings get secure plf110_high_trusted 2>/dev/null | tr -d ' ')
  case ",$TB," in *",$R,"*) ;; *) settings put secure plf110_high_trusted "$([ -n "$TB" ] && echo "$TB,$R" || echo "$R")" 2>/dev/null ;; esac
  echo "已切到 $R Hz，并永久保留（重启后仍生效）。"
  echo "想回退：执行 15-回到144Hz.sh"
else
  # 7.5.11（审计 C6）：试用期只保留设置键一个来源（模块仍兼容读旧的文件）
  rm -f "$ST/highrate.trial" 2>/dev/null
  settings put secure plf110_high_trial_until $((NOW + 180)) 2>/dev/null
  echo "已切到 $R Hz —— 【试用模式，3 分钟】"
  echo "· 画面正常（不花屏、不闪、不黑）→ 执行 14-确认保留高频档.sh 把它留下来；"
  echo "· 画面有问题 → 什么都别做，等 3 分钟会自动回到 144Hz；"
  echo "· 实在不行 → 长按电源键 10 秒强制重启（重启后不会自动回到高频档）。"
fi
sleep 2
echo "当前面板帧率：$(grep -o 'active_fps=[0-9]*' "$S/status" 2>/dev/null | head -1)"
echo "面板真实链路：$(grep -o 'link=[0-9]*' "$S/status" 2>/dev/null | head -1)  （144Hz=1394，165Hz 应为 1600）"
