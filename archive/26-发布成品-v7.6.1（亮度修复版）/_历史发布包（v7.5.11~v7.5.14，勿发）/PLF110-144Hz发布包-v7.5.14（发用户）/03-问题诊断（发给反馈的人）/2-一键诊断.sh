#!/system/bin/sh
# 一键诊断 v3 —— MT管理器直接运行（不用打命令）
# v3 变化：采样前清日志，采样后把“同期框架决策”一起抓下来 —— 掉到 60/120 的那几行能直接对上原因。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  mkdir -p /sdcard/Download 2>/dev/null
  cp "$SELF" /sdcard/Download/_plf110_diag.sh 2>/dev/null
  if [ -f /sdcard/Download/_plf110_diag.sh ]; then exec su -c "sh /sdcard/Download/_plf110_diag.sh"; fi
  exec su -c "sh $SELF"
fi
M=/data/adb/modules/plf110_refresh
ST=/data/adb/plf110_refresh
S=/sys/module/plf110_144_mode/parameters
F=/data/system/refresh_rate_config.xml
W=/sdcard/Download/PLF110-取证
OUT=/sdcard/Download/PLF110-诊断报告.txt
mkdir -p "$W" 2>/dev/null
{
  echo "=== PLF110 诊断报告 v3 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "机型: $(getprop ro.product.model)   固件: $(getprop ro.build.display.id)   Android $(getprop ro.build.version.release)"
  echo "内核: $(uname -r)   身份: uid=$(id -u)（0=root 正常）"
  echo
  echo "--- 1) 模块 ---"
  grep -E '^(id|version|versionCode)=' "$M/module.prop" 2>/dev/null
  echo "ko 校验值: $(md5sum "$M/ko/$(uname -r)/PLF110_144_Mode.ko" 2>/dev/null | cut -c1-32)"
  echo "内核模块状态: $(tr ' ' '\n' < $S/status 2>/dev/null | grep -E '^(installed|verified|imported|active_fps|link|hopping|modes|avail|injections|dry_run)=' | tr '\n' ' ')"
  echo
  echo "--- 2) 档位 / 钉档 / 配置 ---"
  echo "模块记录档位: last.applied.rate=$(cat $ST/last.applied.rate 2>/dev/null)  tier.applied=$(cat $ST/tier.applied 2>/dev/null)"
  echo "钉档: 标记=$([ -f $M/pin ] && echo on || echo off)  pin.rate=$(cat $ST/pin.rate 2>/dev/null)  4-4-4-4 条目数=$(grep -c 'rateId=\"4-4-4-4\"' $F 2>/dev/null)"
  echo "钉住的关键窗口是否在: systemui=$(grep -c 'package=\"com.android.systemui\"[^>]*4-4-4-4' $F 2>/dev/null)  launcher=$(grep -c 'package=\"com.android.launcher\"[^>]*4-4-4-4' $F 2>/dev/null)  mt=$(grep -c 'package=\"bin.mt.plus.canary\"[^>]*4-4-4-4' $F 2>/dev/null)"
  echo "框架渲染上限: $(dumpsys display 2>/dev/null | grep -o 'renderFrameRate [0-9.]*' | head -1)"
  echo "配置 defaultRateId=$(grep -o 'defaultRateId=\"[0-9-]*\"' $F 2>/dev/null | head -1)"
  echo "<config> = $(grep -o '<config [^>]*>' $F 2>/dev/null | head -1 | cut -c1-240)"
  echo
  echo "--- 3) fight.sh 状态 ---"
  sh "$M/fight.sh" 2>&1 | head -12
  echo
  echo "--- 4) 历史日志：框架自认默认档 / 抢档记录 ---"
  logcat -d -s RefreshRate 2>/dev/null | grep -i 'onRefreshRateSettingChange' | tail -4
  logcat -d -s RefreshRate 2>/dev/null | grep -E 'changing from|control panel|lowRate|applow' | tail -8 | cut -c1-190
  echo
  echo "--- 5) 12 秒采样 + 同期框架决策（掉档原因就在下面几行）---"
  logcat -c 2>/dev/null
  i=0
  while [ $i -lt 6 ]; do
    FPS=$(grep -o 'active_fps=[0-9-]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    HOP=$(grep -o 'hopping=[0-9-]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    PKG=$(dumpsys activity activities 2>/dev/null | grep -m1 topResumedActivity | sed -n 's/.*[uU]0 \([^/]*\)\/.*/\1/p')
    [ -z "$PKG" ] && PKG="?"
    echo "  $(date '+%H:%M:%S')  panel=$FPS  hop=$HOP  app=$PKG"
    i=$((i+1)); sleep 2
  done
  echo
  echo "--- 同期 RefreshRate（谁把它拉下去的）---"
  logcat -d -s RefreshRate 2>/dev/null | grep -E 'changing from|COURSE|VOTES|control panel|lowRate|applow|highTemp|windowRefreshRateChanged' | tail -40 | cut -c1-200
  echo
  echo "--- 6) 取证 ---"
  cp -f /my_product/etc/refresh_rate_config.xml "$W/" 2>/dev/null && echo "已复制 refresh_rate_config.xml" || echo "复制配置失败"
  JAR=""
  for p in /my_product/framework/oplus-services.jar /system_ext/framework/oplus-services.jar /system/framework/oplus-services.jar; do
    [ -f "$p" ] && JAR="$p" && break
  done
  [ -n "$JAR" ] && cp -f "$JAR" "$W/" 2>/dev/null && echo "已复制 $(basename $JAR)"
  ls -l "$W" 2>/dev/null
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "================ 完成 ================"
echo "要发我的："
echo "  1) /sdcard/Download/PLF110-诊断报告.txt"
echo "  2) /sdcard/Download/PLF110-取证/ 里的文件"
