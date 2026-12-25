#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
echo "active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1 | cut -d= -f2) link=$(grep -o 'link=[0-9]*' $P/status | head -1 | cut -d= -f2) hop=$(grep -o 'hopping=[0-9]*' $P/status | head -1 | cut -d= -f2)"
echo "avail=$(grep -o 'avail=[0-9]*' $P/status | head -1 | cut -d= -f2)"
echo "loop.pid=$(cat $S/loop.pid 2>/dev/null) alive=$(kill -0 $(cat $S/loop.pid 2>/dev/null) 2>/dev/null && echo yes || echo no)"
echo "uptime=$(cut -d. -f1 /proc/uptime)s"
echo '--- SF modes ---'
dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -E '^ +\{id=[0-9]+,' | sed -n 's/.*{id=\([0-9]*\).*vsyncRate=\([0-9.]*\) Hz.*/  id \1 -> \2/p'
echo '--- sync.log tail ---'
tail -n 6 $S/sync.log
