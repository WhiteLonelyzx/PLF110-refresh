#!/system/bin/sh
L=$(ls -t /data/adb/lspd/log/modules_*.log 2>/dev/null | head -n 1)
echo "log=$L"
grep -i "plf110" "$L" 2>/dev/null | tail -n 15
echo "--- 最近的 settings 注入 ---"
grep -i "com.android.settings" "$L" 2>/dev/null | tail -n 8
