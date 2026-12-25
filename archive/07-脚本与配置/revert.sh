#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "### 立即回退：144Hz"
echo 144 > $P/mode165
sleep 4
settings put secure oplus_customize_screen_refresh_rate 4
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 4
echo "mode165=$(cat $P/mode165)  setting=$(settings get secure oplus_customize_screen_refresh_rate)"
grep -A6 'connector modes:' $P/diag | head -7
echo "panel: $(grep -o 'data_rate=[0-9]* d_rate=0 hopping=[0-9]* active_fps=[0-9-]*' $P/status | head -1)"
grep -o 'frame timing.*' $P/diag | head -1
echo "### 重启同步循环 (v6.2，会强制 mode165=0)"
nohup sh /data/adb/modules/plf110_144_unlock/service.sh >/dev/null 2>&1 &
sleep 8
ps -A -o PID,ARGS 2>/dev/null | grep 'plf110_144_unlock/service.sh' | grep -v grep
tail -2 /data/adb/plf110_144_unlock/log
