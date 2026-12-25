#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
echo '===== module dir logs ====='
ls -la $M/*.log 2>/dev/null
ls -la /data/adb/plf110_refresh/ 2>/dev/null | head -n 20
echo '===== sync.log: 高频相关（最近 25 条） ====='
grep -iE 'high|150|165|160|145|超频' $M/sync.log 2>/dev/null | tail -n 25
echo '===== adapt.log tail ====='
tail -n 12 $M/adapt.log 2>/dev/null
echo '===== sync.log 最近 15 条 ====='
tail -n 15 $M/sync.log 2>/dev/null
echo '===== /data/local/tmp 里的日志 ====='
ls -la /data/local/tmp/*.log /data/local/tmp/*.txt 2>/dev/null | head -n 20
