#!/system/bin/sh
# 刷新率相关开关（改完重启生效）
#   sh fight.sh                看当前状态
#   sh fight.sh nothread       强制关掉厂商动态切换（144 档本来就会自动关，这里是兜底）
#   sh fight.sh nothread-off   取消上面那条强制
#   sh fight.sh nosp           开【调光联动】：选 144 时自动关掉“单脉冲/类 DC 调光”，选别的档位时还原
#   sh fight.sh nosp-off       关【调光联动】
#   sh fight.sh pin            开【钉档】：pin_list.txt 里的应用固定按当前档位走，忽略它们自己的请求
#   sh fight.sh pin-off        关【钉档】
#   sh fight.sh locate         跑 36 秒采样，记录帧率+前台应用（定位谁在抢档）
#   sh fight.sh tier [N]       把框架自己的“默认档位”对齐到第 N 档并让框架热读（默认跟随当前档位）
#   sh fight.sh reload         只让框架重读配置文件（改了配置不想重启时用）
#   sh fight.sh vrr / vrr-off  打开/关闭【触摸空闲降频补丁】（关闭后静止时也保持当前档位）
MODDIR=${0%/*}
ST=/sys/module/plf110_144_mode/parameters
st() { [ -f "$1" ] && echo on || echo off; }
case "$1" in
  nothread)     : > "$MODDIR/nothread" 2>/dev/null; echo "已开【强制关闭厂商动态切换】：重启后生效" ;;
  nothread-off) rm -f "$MODDIR/nothread" 2>/dev/null; echo "已取消【强制关闭厂商动态切换】：重启后生效" ;;
  nosp)         : > "$MODDIR/nosp" 2>/dev/null;     echo "已开【调光联动】：选 144 时自动关单脉冲调光（重启后生效）" ;;
  nosp-off)     rm -f "$MODDIR/nosp" 2>/dev/null;   echo "已关【调光联动】：重启后生效" ;;
  vendor144)    rm -f "$MODDIR/novendor" 2>/dev/null; sh "$MODDIR/vendor144.sh" apply; echo "（重启后框架才按新配置加载）" ;;
  vendor144-off) : > "$MODDIR/novendor" 2>/dev/null; sh "$MODDIR/vendor144.sh" revert; echo "已关【内置 vendor144 补丁】：重启后生效；想再开就 sh fight.sh vendor144" ;;
  pin)          : > "$MODDIR/pin" 2>/dev/null; sh "$MODDIR/vendor144.sh" pin $2; echo "（钉档已开：名单见模块目录 pin_list.txt，跟随你选的档位）" ;;
  pin-off)      rm -f "$MODDIR/pin" 2>/dev/null; sh "$MODDIR/vendor144.sh" pin-off; echo "已关【钉档】" ;;
  locate)       sh "$MODDIR/locate.sh" ;;
  tier)         shift; sh "$MODDIR/vendor144.sh" tier $1 ;;
  reload)       sh "$MODDIR/vendor144.sh" reload ;;
  vrr)          rm -f "$MODDIR/novrr" 2>/dev/null; sh "$MODDIR/vendor144.sh" vrr; echo "（重启后完全生效）" ;;
  vrr-off)      : > "$MODDIR/novrr" 2>/dev/null; sh "$MODDIR/vendor144.sh" vrr-revert ;;
  vrr-strong)   rm -f "$MODDIR/novrr" 2>/dev/null; sh "$MODDIR/vendor144.sh" vrr-strong ;;
  dynframe)     : > "$MODDIR/dynframe" 2>/dev/null; sh "$MODDIR/dynframe.sh" apply ;;
  dynframe-items) sh "$MODDIR/dynframe.sh" apply-items ;;
  dynframe-off) rm -f "$MODDIR/dynframe" 2>/dev/null; sh "$MODDIR/dynframe.sh" revert ;;
  dynframe-status) sh "$MODDIR/dynframe.sh" status ;;
  dynframe-thermal) shift; sh "$MODDIR/dynframe.sh" thermal "$1" ;;
  gamepass)     : > "$MODDIR/gamepass" 2>/dev/null; echo "已开【游戏让路】：游戏在前台时不接管，交还厂商的游戏场景调度" ;;
  gamepass-off) rm -f "$MODDIR/gamepass" 2>/dev/null; echo "已关【游戏让路】：游戏里也按你选的档位接管（默认）" ;;
  165)          sh "$MODDIR/highrate.sh" 165 ;;
  165-keep)     sh "$MODDIR/highrate.sh" 165 --keep ;;
  150)          sh "$MODDIR/highrate.sh" 150 ;;
  144)          sh "$MODDIR/highrate.sh" 144 ;;
  highrate)     echo "当前高频档：$(cat "$MODDIR/use165" 2>/dev/null || echo '144（安全档）')  内核 mode165=$(cat /sys/module/plf110_144_mode/parameters/mode165 2>/dev/null)" ;;
  *)
    echo "nothread=$(st "$MODDIR/nothread")  nosp=$(st "$MODDIR/nosp")  vfp144=$(cat $ST/vfp144 2>/dev/null)"
    echo "vendor144 自动补丁=$([ -f "$MODDIR/novendor" ] && echo off || echo on)  配置=$(grep -q '20990101' /data/system/refresh_rate_config.xml 2>/dev/null && echo 已生效 || echo 未生效)"
    echo "钉档 pin=$([ -f "$MODDIR/pin" ] && echo on || echo off)  当前钉住档位=$(cat /data/adb/plf110_refresh/pin.rate 2>/dev/null || echo 无)  名单条数=$([ -f "$MODDIR/pin_list.txt" ] && grep -v '^#' "$MODDIR/pin_list.txt" | grep -vc '^$' || echo 无)"
    echo "框架默认档 $(grep -o 'defaultRateId=\"[0-9-]*\"' /data/system/refresh_rate_config.xml 2>/dev/null | head -1)（末位=当前档位即已对齐）"
    echo "VRR=$(sh "$MODDIR/vendor144.sh" vrr-state 2>/dev/null)  动效限帧=$(sh "$MODDIR/dynframe.sh" state 2>/dev/null)（default=厂商默认；dynframe 可关）"
    echo "高频档=144/150/165 (当前 $(cat "$MODDIR/use165" 2>/dev/null || echo 144))  内核 mode165=$(cat /sys/module/plf110_144_mode/parameters/mode165 2>/dev/null || echo -)  试用=$(cat /data/adb/plf110_refresh/highrate.trial 2>/dev/null || echo 无)"
    echo "游戏让路=$([ -f "$MODDIR/gamepass" ] && echo 开（游戏不接管）|| echo 关（游戏按档位接管，默认）)  前台=$(cat /data/adb/plf110_refresh/fg.pkg 2>/dev/null || echo ?)  游戏态=$(cat /data/adb/plf110_refresh/game.state 2>/dev/null || echo -)"
    echo "触摸空闲降频 touch_idle=$([ -f /data/system/oplus_vrr_config.json ] && grep -q 'touch_idle": *false' /data/system/oplus_vrr_config.json 2>/dev/null && echo 已关闭 || echo 厂商默认 / 未生效)"
    dumpsys window 2>/dev/null | grep -m2 -E 'mCurrentPickMode|mCurrentDefaultRateId' | sed 's/^ */    /'
    echo "单脉冲调光 display_single_pulse_settings_switch = $(settings get secure display_single_pulse_settings_switch)"
    echo "PWM 调光    display_pwm_settings_switch          = $(settings get secure display_pwm_settings_switch)"
    echo "144 档设置值 oplus_customize_screen_refresh_rate = $(settings get secure oplus_customize_screen_refresh_rate)"
    ;;
esac