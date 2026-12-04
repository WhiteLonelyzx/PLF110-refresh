#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "--- hook 日志 ---"
dmesg | grep -E "ext_param_get|panel flavor" | tail -n 6
echo "--- 当前状态 ---"
grep -o "active_fps=[0-9-]*" $P/status | head -1
grep -o "link=[0-9]*" $P/status | head -1
grep -o "hopping=[0-9]*" $P/status | head -1
grep -E "^active table" $P/diag
