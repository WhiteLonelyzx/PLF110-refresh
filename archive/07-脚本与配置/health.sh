#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "===== 1. 模块状态 ====="
for d in /data/adb/modules/plf110_144 /data/adb/modules/plf110_144_unlock /data/adb/modules/plf110_144_rate; do
  printf "%s: %s %s\n" "$(basename $d)" "$([ -f $d/disable ] && echo DISABLED || echo enabled)" "$([ -f $d/remove ] && echo REMOVE || true)"
done
lsmod | grep -i plf110
echo "loops: $(ps -A -o PID,ARGS 2>/dev/null | grep 'plf110_144_unlock/service.sh' | grep -v grep | wc -l)"
echo "===== 2. 显示状态 ====="
echo "setting=$(settings get secure oplus_customize_screen_refresh_rate) ehe=$(settings get secure extreme_high_enable) retime=$(cat $P/retime)"
grep -o 'data_rate=[0-9]* d_rate=0 hopping=[0-9]* active_fps=[0-9-]*' $P/status | head -1
grep -o 'frame timing.*' $P/diag | head -1
grep -o 'mode_changes=[0-9]*' $P/diag | head -1
echo "===== 3. LSPosed ====="
ps -A -o PID,NAME | grep -c lspd
grep -c "PLF110Rate" /data/adb/lspd/log/verbose_*.log 2>/dev/null | tail -1
echo "===== 4. 面板驱动/能力 ====="
grep -o 'connector modes:' -A0 $P/diag >/dev/null
grep -A6 'connector modes:' $P/diag | head -8
echo "===== 5. 磁盘/日志 ====="
df /data | tail -1
ls -l /data/adb/plf110_144_unlock/log 2>/dev/null | awk '{print "log size:", $5}'
