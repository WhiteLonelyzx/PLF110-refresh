#!/system/bin/sh
L=$(ls -t /data/adb/lspd/log/modules_*.log 2>/dev/null | head -n 1)
echo "log=$L"
echo "== PLF110Rate 全部 =="
grep -a "PLF110Rate" "$L" 2>/dev/null | tail -n 30
