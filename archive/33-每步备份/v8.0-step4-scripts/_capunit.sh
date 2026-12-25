#!/bin/sh
log() { echo "$*"; }

run() {
  _CAP=$1; KRN=$2; FAKE=$3; HR=$4
  VERIFIED_145_KERNELS="6.1.157-android14-11-o-ga05da223fb30"
  settings() {
    if [ "$1" = get ]; then echo "$HR"; elif [ "$1" = put ]; then HR="$4"; fi
  }
  uname() { echo "$KRN"; }
  PLF110_FAKE_UPTIME=$FAKE
  if [ "$_CAP" = "0" ]; then
    # 8.0.4 修复：只有"确定不支持"才清 145 意图。
    # 开机前几十秒 ko 可能还没加载完（sysfs 未就绪），此时 caps 也是 0；
    # 若无条件清意图，会把用户已经选好的 145 静默改回 144。
    _KRN=$(uname -r)
    _WL=0
    for _VK in $VERIFIED_145_KERNELS; do
      case "$_VK" in
        *\*) case "$_KRN" in ${_VK%\*}*) _WL=1 ;; esac ;;
        *)    [ "$_KRN" = "$_VK" ] && _WL=1 ;;
      esac
      [ "$_WL" = "1" ] && break
    done
    _HRX=$(settings get secure plf110_high_rate 2>/dev/null | tr -cd '0-9')
    # 8.0.4：白名单内核但如果开机 2 分钟后 ko 仍未就绪（比如装的是老 ko），
    # 也要把 145 意图清掉，否则用户会看到"选了 145 却一直是 144"。
    _UT=${PLF110_FAKE_UPTIME:-$(cut -d. -f1 /proc/uptime 2>/dev/null)}
    case "$_UT" in ''|*[!0-9]*) _UT=0 ;; esac
    if { [ "$_WL" = "0" ] || [ "$_UT" -gt 120 ]; } && [ "$_HRX" = "145" ]; then
      settings put secure plf110_high_rate 144 2>/dev/null
      settings put secure plf110_high_applied 144 2>/dev/null
      settings put secure plf110_high_state ok 2>/dev/null
      log "caps: 当前内核不支持 145 -> 已回落 144（老方案）"
    fi
  fi
  echo "  -> high_rate 变为: $HR"
}

echo "1) 非白名单内核 + 用户选 145 + uptime 5"; run 0 "6.1.134-android14-11-o-gdead" 5 145
echo "2) 白名单内核 + uptime 5（宽限内）"; run 0 "6.1.157-android14-11-o-ga05da223fb30" 5 145
echo "3) 白名单内核 + uptime 300（超宽限）"; run 0 "6.1.157-android14-11-o-ga05da223fb30" 300 145
echo "4) 白名单内核 + caps=1（正常）"; run 1 "6.1.157-android14-11-o-ga05da223fb30" 5 145
