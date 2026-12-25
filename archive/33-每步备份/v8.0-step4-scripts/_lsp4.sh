#!/system/bin/sh
L=$(ls -t /data/adb/lspd/log/modules_*.log 2>/dev/null | head -n 1)
echo "== 所有 PLF110Rate 行（尾 25）=="
grep -i "PLF110Rate" "$L" 2>/dev/null | tail -n 25
echo "== 异常行 =="
grep -iE "rebuild failed|addPreference|style .* failed|Exception|Throwable" "$L" 2>/dev/null | grep -i refresh | tail -n 10
