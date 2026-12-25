#!/system/bin/sh
S=/data/adb/plf110_refresh
echo "== boot reason =="
getprop sys.boot.reason; getprop ro.boot.bootreason
echo "== pstore =="
ls -la /sys/fs/pstore/ 2>/dev/null
echo "== last_kmsg/console-ramoops 头部 =="
head -c 1200 /sys/fs/pstore/console-ramoops* 2>/dev/null | tail -c 1200
echo
echo "== sync.log 尾 25 行 =="
tail -n 25 $S/sync.log 2>/dev/null
echo "== 当前状态 =="
P=/sys/module/plf110_144_mode/parameters
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null) mode165=$(cat $P/mode165 2>/dev/null)"
echo "status: $(cat $P/status 2>/dev/null)"
echo "high=$(settings get secure plf110_high_rate) caps=$(settings get secure plf110_caps_145) state=$(settings get secure plf110_high_state) applied=$(settings get secure plf110_high_applied)"
