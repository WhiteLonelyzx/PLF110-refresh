#!/system/bin/sh
echo "=== MTK 模式切换报错（最近 10 条） ==="
dmesg | grep -E "not support dst mode|mtk_dsi_mode_change" | tail -n 10
echo "=== black_screen / esd ==="
dmesg | grep -iE "black_screen|esd|recovery" | tail -n 6
