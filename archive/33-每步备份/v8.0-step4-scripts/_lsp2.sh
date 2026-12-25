#!/system/bin/sh
L=$(ls -t /data/adb/lspd/log/modules_*.log 2>/dev/null | head -n 1)
echo "log=$L"
grep -i "plf110.refresh" "$L" 2>/dev/null | tail -n 20
echo "--- settings 注入列表 ---"
grep -i "com.android.settings" "$L" 2>/dev/null | grep -i "module" | tail -n 10
