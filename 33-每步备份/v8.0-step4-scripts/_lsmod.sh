#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
echo "== 目录 =="
ls -la $M | head -n 30
echo "== ko =="
ls -la $M/ko 2>&1 | head -n 10
echo "== find ko 文件 =="
find $M -name "*.ko" 2>/dev/null | head
echo "== update 残留 =="
ls -la /data/adb/modules_update/plf110_refresh 2>/dev/null | head -n 5
echo "== autoload.log 尾 =="
tail -n 15 /data/adb/plf110_refresh/autoload.log 2>/dev/null
