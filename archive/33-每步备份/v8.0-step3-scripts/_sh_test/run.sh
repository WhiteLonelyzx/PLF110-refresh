#!/bin/sh
dumpsys() { cat "$FAKE"; }
. "D:/PLF110-144Hz资料汇总/33-每步备份/v8.0-step3-scripts/_sh_test/funcs.sh"
TAG="$(basename "$FAKE") x sys=$(basename "$SYS")"
echo "== $TAG"
for t in 1 2 3 4; do
  printf "  tier %s -> mode_id [%s]\n" "$t" "$(mode_id_for "$t")"
done
