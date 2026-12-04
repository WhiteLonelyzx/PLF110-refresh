#!/system/bin/sh
echo "=== debugfs 顶层 ==="
ls /sys/kernel/debug 2>/dev/null | head -n 30
echo "=== 找 disp/dsi/drm 相关 ==="
for p in /sys/kernel/debug/disp /sys/kernel/debug/dri /sys/kernel/debug/drm /d/disp /proc/mtkfb /proc/disp; do
  [ -e "$p" ] && echo "FOUND $p" && ls "$p" 2>/dev/null | head -n 8
done
echo "=== /sys/class/graphics ==="
ls /sys/class/graphics/ 2>/dev/null
echo "=== 有没有 vblank/irq 计数可用 ==="
for f in /sys/class/graphics/fb0/*; do echo "$f"; done 2>/dev/null | head -n 20
echo "=== 中断计数（disp/dsi 相关） ==="
grep -iE "disp|dsi|rdma|mutex" /proc/interrupts | head -n 12
