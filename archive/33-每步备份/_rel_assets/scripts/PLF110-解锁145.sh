#!/system/bin/sh
# ============================================================
#  PLF110 145Hz 解锁脚本（只解锁设置页选项，不自动切档）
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
  say "✓ 你的内核本来就在验证白名单里，145 是正常功能，**不需要解锁**"
  say "  直接去设置 → 显示与亮度 → 屏幕刷新率 点 145 即可"
  exit 0
fi

if [ "$UNLOCKED" = "1" ] && [ "$CAP" = "1" ]; then
  say "已经解锁过了（force_145 已存在，caps=1），无需重复运行"
  exit 0
fi

# ---------- 前置检查 ----------
[ -d "$M" ] || { say "✗ 没找到模块目录，请先刷 PLF110 刷新率模块"; exit 1; }
VC=$(grep -o '^versionCode=.*' "$M/module.prop" 2>/dev/null | cut -d= -f2)
case "$VC" in ''|*[!0-9]*) VC=0 ;; esac
say "模块版本 versionCode=$VC"
[ "$VC" -ge 804 ] || { say "✗ 模块太旧：需要 8.0.4 及以上"; exit 1; }
[ -e /sys/module/plf110_144_mode ] || { say "✗ 内核模块没有加载 —— 这颗内核没有可用的 ko，无法解锁"; exit 1; }
[ -w "$P/hi_target" ] || { say "✗ 当前 ko 不支持 145（没有 hi_target）"; exit 1; }

# ---------- 关键：避开 §二十五 的坑 ----------
# hi_enable=1 时内核会拒绝非 144 的 mode165 写入，导致 145 永远切不上去。
if [ "$(cat "$P/hi_enable" 2>/dev/null | tr -cd '0-9')" = "1" ]; then
  echo 0 > "$P/hi_enable" 2>/dev/null
  say "已把 hi_enable 置 0（否则 145 会切不上去）"
fi
echo 0 > "$S/hi.pref" 2>/dev/null

# ---------- 解锁 ----------
: > "$S/force_145"
settings put secure plf110_caps_145 1 2>/dev/null
sleep 2
PID=$(cat "$S/loop.pid" 2>/dev/null)
if [ -z "$PID" ] || ! kill -0 "$PID" 2>/dev/null; then
  cd "$M" 2>/dev/null
  nohup sh "$M/service.sh" >/dev/null 2>&1 &
  sleep 3
fi
CAP=$(settings get secure plf110_caps_145 2>/dev/null | tr -cd '0-9')
am force-stop com.android.settings 2>/dev/null
sleep 1

if [ "$CAP" = "1" ]; then
  say "✓ 已解锁：设置页的 145 Hz 不再显示\"当前内核不支持\"，可以点了"
  say "  打开 设置 → 显示与亮度 → 屏幕刷新率，点【145 Hz】（会黑 1~4 秒）"
  say "  风险：内核未验证，可能花屏/闪屏；连续 3 次失败会自动回退 144"
  say "  想回锁：su -c \"sh /sdcard/Download/PLF110-回锁145.sh\""
else
  say "✗ 解锁失败（caps=${CAP:-空}），请检查模块服务是否在运行"
  exit 1
fi
