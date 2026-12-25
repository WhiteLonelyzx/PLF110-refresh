#!/system/bin/sh
# ============================================================
#  PLF110 145Hz 回锁脚本（撤销解锁，恢复"当前内核不支持"）
# ============================================================
S=/data/adb/plf110_refresh
M=/data/adb/modules/plf110_refresh
P=/sys/module/plf110_144_mode/parameters
LOG=/sdcard/Download/PLF110-145解锁.log
say() { echo "$*"; echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

[ "$(id -u)" = "0" ] || { echo "请用 root 运行：su -c \"sh $0\""; exit 1; }

# ---------- 读白名单（和服务共用同一份，避免两边不一致）----------
WL=$(grep -o '^VERIFIED_145_KERNELS=.*' "$M/service.sh" 2>/dev/null | cut -d= -f2 | tr -d '"')
[ -n "$WL" ] || WL="6.1.157-android14-11-o-ga05da223fb30"
KRN=$(uname -r)
IS_VERIFIED=0
for vk in $WL; do
  case "$vk" in
    *\*) case "$KRN" in ${vk%\*}*) IS_VERIFIED=1 ;; esac ;;
    *)    [ "$KRN" = "$vk" ] && IS_VERIFIED=1 ;;
  esac
  [ "$IS_VERIFIED" = "1" ] && break
done
say "当前内核：$KRN"
say "是否已验证内核：$([ "$IS_VERIFIED" = "1" ] && echo 是 || echo 否)"

CAP=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
case "$CAP" in ''|*[!0-9]*) CAP=0 ;; esac
UNLOCKED=0
[ -f "$S/force_145" ] && UNLOCKED=1

if [ "$IS_VERIFIED" = "1" ]; then
  say "✓ 你的内核在验证白名单里，145 是正常功能，**不回锁**"
  exit 0
fi

if [ "$UNLOCKED" = "0" ] && [ "$CAP" != "1" ]; then
  say "当前没有解锁（force_145 不存在、caps=${CAP}），无需回锁"
  exit 0
fi

say "开始回锁……"
rm -f "$S/force_145"
settings put secure plf110_caps_145 0 2>/dev/null
settings put secure plf110_high_rate 144 2>/dev/null
settings put secure oplus_customize_screen_refresh_rate 4 2>/dev/null
sleep 2

# 若当前正跑在 145 上，先退回 144（走 mode165）
if [ -w "$P/mode165" ] && [ "$(cat "$P/mode165" 2>/dev/null | tr -cd '0-9')" = "145" ]; then
  echo 144 > "$P/mode165" 2>/dev/null
  sleep 3
fi

am force-stop com.android.settings 2>/dev/null
sleep 1
CAP=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
say "当前 caps=${CAP:-空}，active_fps=$(grep -o 'active_fps=[0-9-]*' "$P/status" 2>/dev/null | head -1)"
if [ "$CAP" = "0" ]; then
  say "✓ 已回锁：145 选项重新显示为\"当前内核不支持\"，档位已回 144"
else
  say "⚠ 回锁后 caps 仍为 ${CAP}：可能是服务又把它写成 1（force_145 已删，重启后应恢复 0）"
fi
