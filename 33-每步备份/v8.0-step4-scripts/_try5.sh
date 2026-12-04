#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
echo "=== 意图改 145，避免服务拉回 ==="
settings put secure plf110_high_rate 145
settings put secure plf110_caps_145 1
sleep 2
settings put secure plf110_high_rate 145
echo "avail=$(grep -o 'avail=[0-9]*' $P/status | head -1)"
echo "=== 选 id 5（145）==="
service call SurfaceFlinger 1035 i32 5
sleep 3
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
