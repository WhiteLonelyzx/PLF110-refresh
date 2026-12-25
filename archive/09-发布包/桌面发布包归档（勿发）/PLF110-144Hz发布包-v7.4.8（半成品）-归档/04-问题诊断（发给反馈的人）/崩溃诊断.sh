#!/system/bin/sh
# PLF110 崩溃诊断采集 v2  （纯只读采集：不改模块、不改系统、不重启）
# 用法（第 1 条不要加 su，第 2 条才要 root）：
#   cp /sdcard/崩溃诊断.sh /data/local/tmp/
#   su -c 'sh /data/local/tmp/崩溃诊断.sh'
# 输出：/data/local/tmp/PLF110-崩溃诊断.txt （并自动尝试复制一份到 /sdcard/Download/）
MOD=/data/adb/modules/plf110_refresh
D=/data/adb/plf110_refresh
TMP=/data/local/tmp/PLF110-崩溃诊断.txt
{
  echo '=== PLF110 崩溃诊断 v2 ==='
  echo "采集时间: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "运行身份: uid=$(id -u)   <- 必须是 0；若不是 0，下面 /data/adb 的内容会是空的"
  echo "系统/内核: $(getprop ro.build.display.id) / $(uname -r)"
  echo "内核编译时间: $(uname -v)"
  echo ''
  echo '--- 1) 上次开机原因（判断是 panic 还是 watchdog）---'
  echo "sys.boot.reason        = $(getprop sys.boot.reason)"
  echo "ro.boot.bootreason     = $(getprop ro.boot.bootreason)"
  echo "persist.sys.safemode   = $(getprop persist.sys.safemode)"
  echo ''
  echo '--- 2) 模块当前状态 ---'
  echo "自动停用标记 $MOD/disable : $([ -f "$MOD/disable" ] && echo '有（安全网已生效）' || echo '无')"
  echo "只读标记     $D/inert        : $([ -f "$D/inert" ] && echo '有（只读模式）' || echo '无')"
  echo "模块版本     : $(sed -n 's/^version=//p' "$MOD/module.prop" 2>/dev/null)  versionCode=$(sed -n 's/^versionCode=//p' "$MOD/module.prop" 2>/dev/null)"
  echo ''
  echo '--- 3) 模块内部状态文件（定位卡在哪一步的关键）---'
  echo "实际选中的 ko : $(cat "$D/ko_path" 2>/dev/null)"
  echo "记录的版本号  : $(cat "$D/version" 2>/dev/null)"
  echo "unsupported   : $(cat "$D/unsupported" 2>/dev/null)"
  echo "ko_override   : $(cat "$D/ko_override" 2>/dev/null)"
  echo "推导出的面板偏移 panel_flavors.args : $(cat "$D/panel_flavors.args" 2>/dev/null)"
  echo ''
  echo '== autoload.log（post-fs-data 阶段，尾部 25 行）=='
  tail -n 25 "$D/autoload.log" 2>/dev/null | sed 's/^/  /'
  echo ''
  echo '== adapt.log（面板偏移推导，尾部 20 行）=='
  tail -n 20 "$D/adapt.log" 2>/dev/null | sed 's/^/  /'
  echo ''
  echo '== sync.log（service 同步循环，尾部 25 行）=='
  tail -n 25 "$D/sync.log" 2>/dev/null | sed 's/^/  /'
  echo ''
  echo '--- 4) 内核里有没有残留加载 ---'
  echo "plf110 模块加载数: $(grep -c plf110 /proc/modules 2>/dev/null)"
  ls -l /sys/module/plf110_144_mode/parameters/ 2>/dev/null | sed 's/^/  /'
  echo ''
  echo '--- 5) 模块目录 + ko 校验值（确认刷进去的是哪个包）---'
  ls -l "$MOD" 2>/dev/null | sed 's/^/  /'
  for k in "$MOD"/ko/*/*.ko; do
    [ -f "$k" ] || continue
    echo "  $(md5sum "$k" 2>/dev/null)"
  done
  echo ''
  echo '--- 6) 内核崩溃日志（pstore，最关键）---'
  if [ -d /sys/fs/pstore ]; then
    echo '  pstore 目录内容:'
    ls -l /sys/fs/pstore/ 2>/dev/null | sed 's/^/  /'
    N=0
    for f in /sys/fs/pstore/console-ramoops* /sys/fs/pstore/dmesg-ramoops*; do
      [ -f "$f" ] || continue
      N=$((N+1))
      echo ''
      echo "  ===== $f 尾部 150 行 ====="
      tail -n 150 "$f" 2>/dev/null | sed 's/^/  /'
    done
    [ "$N" = 0 ] && echo '  （空：崩溃日志已被后来的开机覆盖或清理，请看下面第 7 节）'
  else
    echo '  （本机没有 /sys/fs/pstore 目录）'
  fi
  echo ''
  echo '--- 7) dropbox 里的 last_kmsg（pstore 被清掉时的备份）---'
  ls -l /data/system/dropbox/ 2>/dev/null | grep -i -E 'last_kmsg|tombstone|boot' | tail -n 15 | sed 's/^/  /'
  for f in $(ls -t /data/system/dropbox/*LAST_KMSG* 2>/dev/null | head -n 1); do
    echo "  ===== $f 尾部 150 行 ====="
    if command -v zcat >/dev/null 2>&1; then
      zcat "$f" 2>/dev/null | tail -n 150 | sed 's/^/  /'
    else
      echo '  （本机没有 zcat，无法解压；上面列表里有文件名就够了）'
    fi
  done
  echo ''
  echo '--- 8) 老式 last_kmsg / 当前 dmesg 里的模块痕迹 ---'
  ls -l /proc/last_kmsg 2>/dev/null || echo '  （无 /proc/last_kmsg）'
  dmesg 2>/dev/null | grep -i -E 'plf110|144_mode|panel_ext|panel_adapt' | tail -n 20 | sed 's/^/  /'
  echo ''
  echo '=== 采集完成 ==='
} > "$TMP" 2>&1
chmod 644 "$TMP" 2>/dev/null
echo "已生成: $TMP"
echo "大小: $(wc -c < "$TMP" 2>/dev/null) 字节"
if cp "$TMP" /sdcard/Download/ 2>/dev/null; then
  echo '已复制到: /sdcard/Download/PLF110-崩溃诊断.txt   <- 把这个文件发我'
else
  echo '复制到 /sdcard/Download 失败（root 读不到 sdcard 时属正常）'
  echo '请在【不加 su 的普通终端】里执行这一条，把文件搬到能发送的位置：'
  echo "    cp $TMP /sdcard/Download/"
fi