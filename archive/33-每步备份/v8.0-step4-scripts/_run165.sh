#!/system/bin/sh
# 后台跑 hitier（HWC 重载会断 adb，输出落盘）
nohup sh /data/adb/modules/plf110_refresh/hitier.sh 165 > /data/local/tmp/hit165.log 2>&1 &
echo started
