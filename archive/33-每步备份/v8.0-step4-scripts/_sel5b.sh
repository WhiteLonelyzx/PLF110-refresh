#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
settings put system peak_refresh_rate 145
settings put system min_refresh_rate 145
sleep 2
echo "peak=$(settings get system peak_refresh_rate) min=$(settings get system min_refresh_rate)"
service call SurfaceFlinger 1035 i32 5
sleep 4
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
