#!/system/bin/sh
echo "service syntax: $(sh -n /data/local/tmp/v80_service.sh && echo OK)"
echo "setrate syntax: $(sh -n /data/local/tmp/v80_setrate.sh && echo OK)"
echo "--- SF displayModes (内置屏) ---"
dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -E '^ +\{id=[0-9]+,'
echo "--- lookup ---"
for f in 30 60 90 120 144; do
  M=$(dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -E '^ +\{id=[0-9]+,' | grep -E "vsyncRate=${f}\.0" | head -n 1 | sed -n 's/.*{id=\([0-9][0-9]*\),.*/\1/p')
  echo "  fps ${f} -> id ${M:-NONE}"
done
