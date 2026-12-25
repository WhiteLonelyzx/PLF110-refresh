#!/system/bin/sh
echo "=== 历史上 150/158 是否真的切上去过（sync.log 全量里的 150 相关） ==="
grep -E "150" /data/adb/plf110_refresh/sync.log | tail -n 20
