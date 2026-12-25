#!/system/bin/sh
echo "== lspd 进程 =="
ps -A 2>/dev/null | grep -i lspd | head -n 3
echo "== lspd 目录 =="
ls /data/adb/lspd 2>/dev/null
ls /data/adb/lspd/config 2>/dev/null
echo "== 模块列表 =="
ls /data/adb/modules 2>/dev/null | tr "\n" " "
echo
echo "== 设置进程 =="
ps -A 2>/dev/null | grep com.android.settings | head -n 2
echo "== LSPosed 相关日志 =="
logcat -d 2>/dev/null | grep -iE "LSPosed|lspd" | tail -n 12
