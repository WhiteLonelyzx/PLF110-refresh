#!/system/bin/sh
echo "=== debugfs 里有没有 disp/dsi 计数器 ==="
ls /sys/kernel/debug/disp/ 2>/dev/null | head -n 20
ls /d/disp 2>/dev/null | head -n 20
for f in /sys/kernel/debug/disp/dsi0/fps /sys/kernel/debug/disp/disp_lcm0/fps /d/disp/dsi0/fps; do
  [ -f "$f" ] && { printf "%s = " "$f"; cat "$f"; }
done
echo "=== fb 帧计数（两个时间点差） ==="
cat /sys/class/graphics/fb0/vsync_event 2>/dev/null | head -c 80
echo
echo "=== 当前档位与帧节拍 ==="
grep -o "active_fps=[0-9-]*" /sys/module/plf110_144_mode/parameters/status | head -1
grep -E "^frame timing" /sys/module/plf110_144_mode/parameters/diag
