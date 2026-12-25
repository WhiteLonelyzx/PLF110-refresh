#!/system/bin/sh
echo "=== 系统里的刷新率配置 ==="
ls -l /my_product/etc/ 2>/dev/null | grep -i -E "refresh|rate|display|panel" | head -n 15
ls -l /my_product/etc/display 2>/dev/null | head -n 10
echo "=== 找 json ==="
find /my_product /odm /system_ext -maxdepth 4 -iname "*refresh*" 2>/dev/null | head -n 20
echo "=== settings 里的刷新率 ==="
settings get system peak_refresh_rate
settings get system min_refresh_rate
settings get system oplus_refresh_rate
echo "=== persist 属性 ==="
getprop | grep -i -E "refresh|dfps|fps" | head -n 15
