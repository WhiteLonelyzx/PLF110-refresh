#!/system/bin/sh
# locate.sh（抢档定位）—— 只读采样：每 2 秒记一次【面板实际帧率 + 当前前台应用】
# 用途：找出到底是谁把 144 拉回去（桌面？微信？还是某个工具类 App）
# 用法：sh /data/adb/modules/plf110_refresh/locate.sh        （跑 36 秒）
# 建议：脚本一启动就立刻切到要测的应用，让屏幕亮着别动；采样期间不要停在终端界面（终端自己会请求 120）
S=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
OUT=/data/local/tmp/PLF110-抢档定位.txt
{
  echo "=== PLF110 抢档定位 v1 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')   内核: $(uname -r)"
  echo "模块: $(grep -E '^(version|versionCode)=' $M/module.prop 2>/dev/null | tr '\n' ' ')"
  echo "档位: oplus_customize_screen_refresh_rate=$(settings get secure oplus_customize_screen_refresh_rate)  peak=$(settings get system peak_refresh_rate)  min=$(settings get system min_refresh_rate)"
  echo "补丁: $(grep -q 20990101 /data/system/refresh_rate_config.xml 2>/dev/null && echo 已生效 || echo 未生效)   钉档: $([ -f $M/pin ] && cat /data/adb/plf110_refresh/pin.rate 2>/dev/null || echo off)"
  echo ""
  echo "--- 每 2 秒一行：帧率 / 前台应用 / 渲染上限 ---"
  i=0
  while [ $i -lt 18 ]; do
    FPS=$(grep -o 'active_fps=[0-9-]*' $S/status 2>/dev/null | head -1 | cut -d= -f2)
    PKG=$(dumpsys activity activities 2>/dev/null | grep -m1 'topResumedActivity' | sed -n 's/.*[uU]0 \([^/]*\)\/.*/\1/p')
    [ -z "$PKG" ] && PKG=$(dumpsys window 2>/dev/null | grep -m1 'mCurrentFocus' | sed -n 's/.*[uU]0 \([^/]*\)\/.*/\1/p')
    [ -z "$PKG" ] && PKG="?"
    [ -z "$PKG" ] && PKG="?"
    echo "  $(date '+%H:%M:%S')  fps=$FPS  app=$PKG"
    i=$((i+1))
    sleep 2
  done
  echo ""
  echo "--- 怎么看 ---"
  echo "  fps 掉到 60/120 的那些行，看同一行 app= 是谁，就是它在抢档；"
  echo "  连桌面/系统界面里也掉 -> 不是单个应用的事，用 sh fight.sh pin 把常用的钉住。"
} > "$OUT" 2>&1
cat "$OUT"
echo ""
if cp "$OUT" /sdcard/Download/ 2>/dev/null; then
  echo "已复制到: /sdcard/Download/PLF110-抢档定位.txt   <- 把这个文件发我"
else
  echo "复制到 /sdcard/Download 失败（root 读不到 sdcard 时正常），请在普通终端执行："
  echo "    cp $OUT /sdcard/Download/"
fi
