#!/system/bin/sh
# 高亮度诊断.sh —— 一次性抓全“高亮度下频闪”的现场（纯只读）
# 用法（第 1 条不要 su，第 2 条要）：
#   cp /sdcard/高亮度诊断.sh /data/local/tmp/
#   su -c 'sh /data/local/tmp/高亮度诊断.sh'
# 输出：/data/local/tmp/PLF110-高亮度诊断.txt （并尝试复制到 /sdcard/Download/）
S=/sys/module/plf110_144_mode/parameters
D=/data/adb/plf110_refresh
M=/data/adb/modules/plf110_refresh
OUT=/data/local/tmp/PLF110-高亮度诊断.txt
LOG=/data/local/tmp/_rr.log
PIDF=/data/local/tmp/_rr.pid

{
  echo "=== PLF110 高亮度诊断 v1 ==="
  echo "采集时间: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "系统/内核: $(getprop ro.build.display.id) / $(uname -r)"
  echo "模块版本: $(grep -E '^(version|versionCode)=' $M/module.prop 2>/dev/null | tr '\n' ' ')"
  echo "档位设置: oplus_customize_screen_refresh_rate=$(settings get secure oplus_customize_screen_refresh_rate)  peak=$(settings get system peak_refresh_rate)  min=$(settings get system min_refresh_rate)"
  echo "亮度: screen_brightness=$(settings get system screen_brightness)  自动亮度模式=$(settings get system screen_brightness_mode)"
  echo "开关: nosp=$([ -f $M/nosp ] && echo on || echo off)  nothread=$([ -f $M/nothread ] && echo on || echo off)  vfp144=$(cat $S/vfp144 2>/dev/null)  retime=$(cat $S/retime 2>/dev/null)"
  echo "厂商配置 <config>: $(grep -o '<config [^>]*>' /data/system/refresh_rate_config.xml 2>/dev/null | head -1)"
  echo "渲染上限: $(dumpsys display 2>/dev/null | grep -o 'renderFrameRate [0-9.]*' | head -1)"
  echo "app_extreme_high_refresh_switch=$(settings get global app_extreme_high_refresh_switch)"
  echo ""
  echo "--- 1) 采样 20 秒（每 2 秒一行）：保持高亮度、屏幕亮着别动 ---"
  logcat -c 2>/dev/null
  logcat -s RefreshRate VRR DisplayModeController OplusFloorRefreshRateController > $LOG 2>/dev/null &
  echo $! > $PIDF
  i=0
  while [ $i -lt 10 ]; do
    echo "  $(date '+%H:%M:%S')  $(grep -o 'active_fps=[0-9-]*' $S/status 2>/dev/null | head -1)  $(grep -o 'hopping=[0-9-]*' $S/status 2>/dev/null | head -1)"
    sleep 2
    i=$((i+1))
  done
  kill "$(cat $PIDF 2>/dev/null)" 2>/dev/null
  sleep 1
  echo ""
  echo "--- 2) 框架日志关键行统计（判因用）---"
  for k in enterHighBrightnessMode highBrightnessRateId BrightnessChangeToFlicker BrightnessFlicker highTempRefreshRateChanged appSwitchBoostMaxTemperature "Refresh rate changing" windowRefreshRateChanged adjustRefreshForDefaultMax extremeHigh "force reset MIN_REFRESH_RATE"; do
    echo "  [$k] $(grep -c "$k" $LOG 2>/dev/null) 次"
  done
  echo ""
  echo "--- 3) 框架日志尾部 60 行 ---"
  tail -n 60 $LOG 2>/dev/null
  echo ""
  echo "--- 4) 我们的同步循环日志尾部 10 行 ---"
  tail -n 10 $D/sync.log 2>/dev/null
  echo ""
  echo "=== 采集完成 ==="
} > $OUT 2>&1

chmod 644 $OUT 2>/dev/null
echo "已生成: $OUT   ($(wc -c < $OUT 2>/dev/null) 字节)"
if cp $OUT /sdcard/Download/ 2>/dev/null; then
  echo "已复制到: /sdcard/Download/PLF110-高亮度诊断.txt   <- 把这个文件发我"
else
  echo "复制到 /sdcard/Download 失败，请在普通终端里执行:"
  echo "    cp $OUT /sdcard/Download/"
fi
