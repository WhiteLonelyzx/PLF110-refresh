#!/system/bin/sh
S=/data/adb/plf110_refresh
echo "loop.pid=$(cat $S/loop.pid 2>/dev/null)"
echo "ps: $(ps -A 2>/dev/null | grep -c "service.sh")"
ps -A 2>/dev/null | grep service.sh | head -n 3
echo "tier=$(settings get secure oplus_customize_screen_refresh_rate) high=$(settings get secure plf110_high_rate) intent=$(settings get secure plf110_tier_intent)"
echo "last.rate=$(cat $S/last.rate 2>/dev/null)"
echo "--- sync.log 行数/末行 ---"
wc -l < $S/sync.log
tail -n 3 $S/sync.log
