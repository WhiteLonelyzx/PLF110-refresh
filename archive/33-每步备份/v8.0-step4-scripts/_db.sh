#!/system/bin/sh
D=/data/adb/lspd/config/modules_config.db
echo "== db 里出现的包名 =="
grep -a -o "com\.plf110\.[a-z]*" $D $D-wal 2>/dev/null | sort -u | head -n 10
echo "== 是否有 enabled 痕迹（粗略） =="
grep -a -c "com\.plf110\.refresh" $D 2>/dev/null
echo "== LSPosed 日志尾 =="
ls -la /data/adb/lspd/log 2>/dev/null | head -n 5
tail -n 20 /data/adb/lspd/log/modules.log 2>/dev/null
