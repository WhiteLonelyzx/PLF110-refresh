#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "=== SF 模式表 ==="
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -E "vsyncRate=(120|144|145|90|60|30)\.00" | head -n 8
echo "=== 选 id 5 (145) ==="
service call SurfaceFlinger 1035 i32 5
sleep 4
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) mode=$(grep -o 'active=-*[0-9]*' $P/diag | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
