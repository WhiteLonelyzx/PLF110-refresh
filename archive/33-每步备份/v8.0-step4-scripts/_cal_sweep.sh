#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
for v in 6 11 16 27; do
  echo $v > $P/vfp144
  sleep 1
  service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
  sleep 1
  service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
  sleep 6
  echo "=== vfp=$v  $(grep -E '^frame timing' $P/diag)"
done
