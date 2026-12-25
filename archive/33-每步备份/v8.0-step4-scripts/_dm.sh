#!/system/bin/sh
echo "=== dmesg (plf110 最近 10 条) ==="
dmesg | grep plf110_144_mode | tail -n 10
echo "=== 内核侧错误/告警（最近 12 条） ==="
dmesg | grep -iE "plf110|boost did not|link switch|refused" | tail -n 12
