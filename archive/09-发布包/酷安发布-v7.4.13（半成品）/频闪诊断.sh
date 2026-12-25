#!/system/bin/sh
# PLF110 频闪诊断采集 v1（纯只读，不改任何设置）
# 用法（第 1 条不要 su，第 2 条才要）：
#   cp /sdcard/频闪诊断.sh /data/local/tmp/
#   su -c 'sh /data/local/tmp/频闪诊断.sh'
# 输出：/data/local/tmp/PLF110-频闪报告.txt （并尝试复制到 /sdcard/Download/）
S=/sys/module/plf110_144_mode/parameters
M=/data/adb/modules/plf110_refresh
D=/data/adb/plf110_refresh
TMP=/data/local/tmp/PLF110-频闪报告.txt
{
  echo "=== PLF110 频闪诊断 v1 ==="
  echo "采集时间: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "运行身份: uid=$(id -u)   (必须是 0)"
  echo "系统/内核: $(getprop ro.build.display.id) / $(uname -r)"
  echo "模块版本: $(grep -E '^(version|versionCode)=' "$M/module.prop" 2>/dev/null | tr '\n' ' ')"
  echo "开关状态: nofight=$([ -f "$M/nofight" ] && echo on || echo off)  nothread=$([ -f "$M/nothread" ] && echo on || echo off)  inert=$([ -f "$D/inert" ] && echo yes || echo no)  first_boot=$([ -f "$M/first_boot" ] && echo yes || echo no)"
  echo ""
  echo "--- 1) 24 秒采样：面板实际帧率（每 2 秒一行）---"
  i=0
  while [ $i -lt 12 ]; do
    echo "  $(date '+%H:%M:%S')  $(grep -o 'active_fps=[0-9-]*' "$S/status" 2>/dev/null)  $(grep -o 'hopping=[0-9-]*' "$S/status" 2>/dev/null)  $(grep -o 'link=[0-9]*' "$S/status" 2>/dev/null)  $(grep -o 'retime=[01]' "$S/status" 2>/dev/null)"
    sleep 2
    i=$((i+1))
  done
  echo ""
  echo "--- 2) 档位设置与系统刷新率相关属性 ---"
  echo "  oplus_customize_screen_refresh_rate = $(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)"
  echo "  extreme_high_enable                 = $(settings get secure extreme_high_enable 2>/dev/null)"
  echo "  system peak_refresh_rate            = $(settings get system peak_refresh_rate 2>/dev/null)"
  getprop | grep -i -E 'refreshrate|refresh.rate|forbid.refresh|scupolicy' | sed 's/^/  /'
  echo ""
  echo "--- 3) 模块体检（status）---"
  cat "$S/status" 2>/dev/null | sed 's/^/  /'
  echo ""
  echo "--- 4) 同步循环日志（尾 30 行）---"
  tail -n 30 "$D/sync.log" 2>/dev/null | sed 's/^/  /'
  echo ""
  echo "--- 5) 内核日志里的模块痕迹（尾 20 行）---"
  dmesg 2>/dev/null | grep -a -i plf110 | tail -n 20 | sed 's/^/  /'
  echo ""
  echo "--- 6) 拉锯计数（7.4.4 起才有）---"
  echo "  fight.count = $(cat "$D/fight.count" 2>/dev/null)"
  echo "  last.rate   = $(cat "$D/last.rate" 2>/dev/null)"
  echo ""
  echo "=== 采集完成 ==="
} > "$TMP" 2>&1
chmod 644 "$TMP" 2>/dev/null
echo "已生成: $TMP  ($(wc -c < "$TMP" 2>/dev/null) 字节)"
if cp "$TMP" /sdcard/Download/ 2>/dev/null; then
  echo "已复制到: /sdcard/Download/PLF110-频闪报告.txt  <- 把这个文件发我"
else
  echo "复制到 /sdcard/Download 失败（root 读不到 sdcard 时属正常），请在普通终端执行:"
  echo "    cp $TMP /sdcard/Download/"
fi
