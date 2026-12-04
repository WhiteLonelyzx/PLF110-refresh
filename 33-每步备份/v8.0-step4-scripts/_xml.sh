#!/system/bin/sh
F=/my_product/etc/refresh_rate_config.xml
echo "=== 出现过的帧率值 ==="
grep -o -E ">[0-9]{2,3}(\.[0-9]+)?<" $F | tr -d "<>" | sort -n | uniq -c | head -n 20
echo "=== 结构（前 40 行） ==="
head -n 40 $F
