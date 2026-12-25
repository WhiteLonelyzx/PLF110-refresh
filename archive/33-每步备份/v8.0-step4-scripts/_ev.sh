#!/system/bin/sh
# 取 165 现场：帧节拍统计 + DSI/DISP 报错
P=/sys/module/plf110_144_mode/parameters
echo "=== status 关键项 ==="
for k in verified active_fps data_rate d_rate hopping link avail stale; do
  printf "  %s=" "$k"; grep -o "${k}=[0-9-]*" $P/status | head -1 | cut -d= -f2
done
echo "=== diag: 帧节拍 ==="
grep -E "^(frame timing|active table|hi modes)" $P/diag
echo "=== dmesg: DISP/DSI 报错 ==="
dmesg | grep -iE "underflow|under-run|fifo|te time|dsi.*(err|fail|timeout)|esd|recovery|cmdq.*timeout|plf110" | tail -n 25
echo "=== 渲染侧（SF vsync） ==="
dumpsys SurfaceFlinger --displays 2>/dev/null | awk "/^Display /{n++} n>=2{exit} {print}" | grep -E "activeMode|renderRate"
