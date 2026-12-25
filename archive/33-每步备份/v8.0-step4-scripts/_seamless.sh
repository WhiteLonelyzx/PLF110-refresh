#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "=== 1) 注入 145 为真实档位 ==="
echo 1 > $S/hi.pref
echo 1 > $P/hi_enable
sleep 6
echo "avail=$(grep -o 'avail=[0-9]*' $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -E "vsyncRate=(144|145)\.00" | head -n 4
echo "=== 2) 试 cmd display ==="
cmd display set-user-preferred-display-mode 1080x2392@145 2>&1 | head -n 3
sleep 3
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
