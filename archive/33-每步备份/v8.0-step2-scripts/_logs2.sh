#!/system/bin/sh
S=/data/adb/plf110_refresh
echo '===== sync.log: 高频/超频相关（最近 30 条） ====='
grep -iE 'high|150|165|160|145|超频' $S/sync.log 2>/dev/null | tail -n 30
echo '===== sync.log 最近 12 条 ====='
tail -n 12 $S/sync.log 2>/dev/null
echo '===== adapt.log 最近 14 行 ====='
tail -n 14 $S/adapt.log 2>/dev/null
echo '===== highrate.boot.armed ====='
cat $S/highrate.boot.armed 2>/dev/null
echo '===== 关键状态文件 ====='
for f in last.applied.rate pin.rate ko_path; do echo "-- $f: $(cat $S/$f 2>/dev/null)"; done
