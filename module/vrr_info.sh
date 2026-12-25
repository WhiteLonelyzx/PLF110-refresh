#!/system/bin/sh
# 7-取VRR配置 —— 找“触摸空闲降频”的开关（MT管理器长按执行，不用打命令）
# 背景：你这台固件的“触摸空闲 4 秒后降频”是由一个配置文件控制的：
#   /data/system/oplus_vrr_config.json（可写） 与 /my_product/etc/oplus_vrr_config.json（只读）
# 这个脚本把它们复制出来 + 打印出来，我拿到后就能给模块加一个“关掉触摸空闲降频”的补丁。
SELF="$0"
case "$SELF" in /*) ;; *) SELF="$(pwd)/$SELF" ;; esac
if [ "$(id -u)" != "0" ]; then
  cp "$SELF" /sdcard/Download/PLF110-工具/_vrr.sh 2>/dev/null || cp "$SELF" /sdcard/Download/_vrr.sh 2>/dev/null
  if [ -f /sdcard/Download/PLF110-工具/_vrr.sh ]; then exec su -c "sh /sdcard/Download/PLF110-工具/_vrr.sh"; fi
  if [ -f /sdcard/Download/_vrr.sh ]; then exec su -c "sh /sdcard/Download/_vrr.sh"; fi
  exec su -c "sh $SELF"
fi
W=/sdcard/Download/PLF110-取证
OUT=/sdcard/Download/PLF110-VRR配置.txt
mkdir -p "$W" 2>/dev/null
{
  echo "=== PLF110 VRR(触摸空闲)配置调查 ==="
  echo "时间: $(date '+%Y-%m-%d %H:%M:%S')  内核: $(uname -r)"
  echo
  echo "--- 1) 两个配置文件 ---"
  ls -l /data/system/oplus_vrr_config.json /my_product/etc/oplus_vrr_config.json 2>&1
  cp -f /data/system/oplus_vrr_config.json "$W/oplus_vrr_config.data.json" 2>/dev/null && echo "已复制 data 侧 -> PLF110-取证/oplus_vrr_config.data.json"
  cp -f /my_product/etc/oplus_vrr_config.json "$W/oplus_vrr_config.sys.json" 2>/dev/null && echo "已复制 sys 侧 -> PLF110-取证/oplus_vrr_config.sys.json"
  echo
  echo "--- 2) data 侧内容（可写的那份，最关键）---"
  cat /data/system/oplus_vrr_config.json 2>/dev/null
  echo
  echo "--- 3) sys 侧内容（只读那份，前 4000 字符）---"
  head -c 4000 /my_product/etc/oplus_vrr_config.json 2>/dev/null
  echo
  echo "--- 4) 相关服务与开关 ---"
  service list 2>/dev/null | grep -i -E 'vrr|refresh' | head -10
  getprop 2>/dev/null | grep -i -E 'vrr|adfr' | head -10
  echo
  echo "--- 5) 当前帧率（供对照）---"
  grep -o -E 'active_fps=[0-9-]*|hopping=[0-9-]*' /sys/module/plf110_144_mode/parameters/status | tr '\n' ' '; echo
} > "$OUT" 2>&1
cat "$OUT" 2>/dev/null
echo ""
echo "要发我的两样："
echo "  1) /sdcard/Download/PLF110-VRR配置.txt"
echo "  2) /sdcard/Download/PLF110-取证/ 里的 oplus_vrr_config.data.json 与 oplus_vrr_config.sys.json"
