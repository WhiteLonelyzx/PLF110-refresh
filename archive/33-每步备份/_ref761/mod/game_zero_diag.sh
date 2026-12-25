#!/system/bin/sh
# PLF110 144Hz 模块 —— 8-游戏掉零诊断（MT管理器长按 → 执行，不用打命令）
# 用途：抓“游戏里面板帧率从 144 反复掉到 0 / 掉档”的现场
# 输出：/sdcard/Download/PLF110-游戏掉零诊断.txt   ← 把这个文件发作者
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_zero.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_zero.sh ]; then exec su -c "sh /sdcard/Download/_plf110_zero.sh"; fi
  exec su -c "sh $SELF"
fi

S=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
ST=/data/adb/plf110_refresh
OUT=/sdcard/Download/PLF110-游戏掉零诊断.txt
GAME=com.tencent.tmgp.pubgmhd
K=0; C0=0; C1=0; C2=0

{
  echo "=== PLF110 游戏掉零诊断 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')   内核: $(uname -r)"
  echo "模块: $(grep -E '^version=' "$M/module.prop" 2>/dev/null)"
  echo "档位: $(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)  peak=$(settings get system peak_refresh_rate 2>/dev/null)  min=$(settings get system min_refresh_rate 2>/dev/null)"
  echo "面板表: $(grep -o 'fps=[0-9,]*' "$S/status" 2>/dev/null | head -1)"
  echo "游戏让路: $([ -f "$M/gamepass" ] && echo '开（游戏不接管）' || echo '关（游戏按档位接管）')   前台缓存=$(cat "$ST/fg.pkg" 2>/dev/null)   游戏态=$(cat "$ST/game.state" 2>/dev/null)"
  echo ""
  echo "--- 厂商特性快照（这些是会跟模块抢刷新率的东西）---"
  for k in oplus_customize_screen_refresh_rate extreme_high_enable display_memc_game_enable app_extreme_high_refresh_switch coloros_screen_refresh_rate oplus_refreshrate_override; do
    echo "  $k : secure=$(settings get secure $k 2>/dev/null)  system=$(settings get system $k 2>/dev/null)  global=$(settings get global $k 2>/dev/null)"
  done
  echo "  属性:"
  getprop 2>/dev/null | grep -iE 'adfr|vrr|refreshrate|refresh_rate|memc|frc|extreme|pixelworks' | sed 's/^/    /'
  echo "  模块状态: 档位=$(cat "$ST/last.rate" 2>/dev/null) 钉档=$(cat "$ST/pin.rate" 2>/dev/null) 框架默认档=$(cat "$ST/tier.applied" 2>/dev/null)"
  echo "  生效配置属性: $(grep -o '<refresh_rate_config[^>]*>' /data/system/refresh_rate_config.xml 2>/dev/null | head -1)"
  echo "  生效 defaultRateId: $(grep -o 'defaultRateId="[0-9-]*"' /data/system/refresh_rate_config.xml 2>/dev/null | head -1)"
  echo "  厂商原始配置属性: $(grep -o '<refresh_rate_config[^>]*>' /my_product/etc/refresh_rate_config.xml 2>/dev/null | head -1)"
  echo "  厂商条目（原始）:"
  grep -o "<item package=\"$GAME\"[^>]*>" /my_product/etc/refresh_rate_config.xml 2>/dev/null | sed 's/^/    /'
  echo "  厂商条目（当前生效，末尾那条是模块钉档）:"
  grep -o "<item package=\"$GAME\"[^>]*>" /data/system/refresh_rate_config.xml 2>/dev/null | sed 's/^/    /'
  echo "  ADFR/触摸空闲配置: 数据侧 touch_idle=$(grep -o '"touch_idle"[^,]*' /data/system/oplus_vrr_config.json 2>/dev/null)  系统侧 touch_idle=$(grep -o '"touch_idle"[^,]*' /my_product/etc/oplus_vrr_config.json 2>/dev/null)"
  echo "  ADFR 2minfps 配置文件: $([ -f /data/system/multimedia_display_adfr2minfps_config.xml ] && echo '数据侧有' || echo '数据侧无') / $([ -f /my_product/etc/multimedia_display_adfr2minfps_config.xml ] && echo '系统侧有' || echo '系统侧无')"
  echo "  报点率/adfr 相关 dumpsys:"
  dumpsys SurfaceFlinger 2>/dev/null | grep -iE 'renderFrameRate|activeMode|RefreshRate' | head -8 | sed 's/^/    /'
  echo ""
  echo "--- 启动前基线（内核模块 diag 的帧统计）---"
  grep -E 'frame timing|active table|has_144|^panel=' "$S/diag" 2>/dev/null | head -6 | sed 's/^/  /'
  echo ""
  echo ">>> 现在切回游戏！15 秒后开始逐秒采样，共 60 秒，采样期间不要退出游戏"
  sleep 15
  echo ""
  echo "--- 逐秒采样 ---"
  echo "panel=面板真实帧率(0 就是掉零)  dsi=DSI链路  d_rate/hop=驱动状态  doze=息屏  render=框架渲染上限  app=前台"
  logcat -c 2>/dev/null
  i=1; PREV=""
  while [ $i -le 60 ]; do
    ST2=$(cat "$S/status" 2>/dev/null)
    F=$(echo "$ST2" | grep -o 'active_fps=[0-9-]*' | head -1 | cut -d= -f2)
    LK=$(echo "$ST2" | grep -o 'link=[0-9]*' | head -1 | cut -d= -f2)
    DR=$(echo "$ST2" | grep -o 'd_rate=[0-9]*' | head -1 | cut -d= -f2)
    HP=$(echo "$ST2" | grep -o 'hopping=[0-9]*' | head -1 | cut -d= -f2)
    DZ=$(echo "$ST2" | grep -o 'doze=[0-9]*' | head -1 | cut -d= -f2)
    case "$F" in 144|143|142) C0=$((C0+1)) ;; 120) C1=$((C1+1)) ;; *) [ -n "$F" ] && C2=$((C2+1)) ;; esac
    [ -z "$F" ] && F="?"
    MARK=""
    if [ -n "$PREV" ] && [ "$F" != "$PREV" ]; then MARK="  <<<< 变化 $PREV -> $F"; K=$((K+1)); fi
    PREV="$F"
    if [ $((i % 5)) = 0 ]; then
      RF=$(dumpsys display 2>/dev/null | grep -o 'renderFrameRate [0-9.]*' | head -1 | awk '{print $2}')
      APP=$(dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|ResumedActivity' | sed -n 's/.*[uU]0[0-9a-zA-Z]* \([^ ]*\)\/.*/\1/p')
      echo "t=$i  panel=$F dsi=$LK d_rate=$DR hop=$HP doze=$DZ render=$RF app=$APP$MARK"
      grep -o 'frame timing:.*' "$S/diag" 2>/dev/null | head -1 | sed 's/^/        /'
    else
      echo "t=$i  panel=$F dsi=$LK d_rate=$DR hop=$HP doze=$DZ$MARK"
    fi
    i=$((i+1)); sleep 1
  done
  echo ""
  echo "--- 采样结束（帧间隔直方图 / 丢帧数 / 模式切换次数）---"
  grep -E 'frame timing|active table' "$S/diag" 2>/dev/null | head -4 | sed 's/^/  /'
  echo ""
  echo "--- 这 60 秒的刷新率/ADFR 相关日志（最多 80 行）---"
  logcat -d -v time -t 4000 2>/dev/null | grep -iE 'refresh|adfr|vrr|DisplayModeController|gamescene|game_scene|switchmode|setmode|memc|frc' | tail -80
  echo ""
  echo "--- 模块自己的模式切换轨迹（末尾 25 行）---"
  sed -n '/^trace:/,$p' "$S/diag" 2>/dev/null | tail -25
  echo ""
  echo "=== 结论 ==="
  echo "144(含143/142) 采样 $C0 次 / 120 采样 $C1 次 / 其它或读不到 $C2 次；面板帧率发生变化 $K 次"
  if [ "$K" -gt 3 ] || [ "$C2" -gt 0 ]; then
    echo "判定：采样期间面板帧率不稳或出现掉零（见上面所有带 <<<< 的行）→ 把本文件发作者"
  else
    echo "判定：这 60 秒面板稳定在 $PREV —— 掉零只在特定场景触发（刚进游戏/切场景/开镜/结算）"
    echo "      请再跑一次；或在游戏里真的看到掉零时，马上退到桌面再执行本脚本，把现场抓下来"
  fi
  echo ""
  echo "--- 怎么读 ---"
  echo "panel=0 连续多行 = 期间面板被切走或进入息屏；panel 在 144/120 之间反复 = 有别的进程在抢档"
  echo "frame timing 里的 gaps 变大 / hist(ms) 里 >=19ms 变多 = 真的卡帧（丢帧）"
  echo "mode_changes 在 60 秒里涨很多 = 显示模式被反复重选（每次重选都会有一次黑帧/停顿）"
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "已输出：/sdcard/Download/PLF110-游戏掉零诊断.txt   <- 把这个发作者"
