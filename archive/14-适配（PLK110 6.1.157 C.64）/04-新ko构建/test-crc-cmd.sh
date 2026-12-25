#!/system/bin/sh
# 验证给对方的采集命令（只取 __crc_* 与 linux_banner 的地址）
KP=/proc/sys/kernel/kptr_restrict
ORIG=$(cat $KP 2>/dev/null)
echo "kptr_restrict 原值=$ORIG"
echo 0 > $KP 2>/dev/null && echo "已临时解除" || echo "解除失败"
grep -E " (linux_banner|__crc_)" /proc/kallsyms > /sdcard/plf110-crc-test.txt 2>/dev/null
echo $ORIG > $KP 2>/dev/null
echo "还原为 $(cat $KP)"
echo "输出行数: $(wc -l < /sdcard/plf110-crc-test.txt)"
echo "文件大小: $(wc -c < /sdcard/plf110-crc-test.txt) 字节"
echo "前 5 行:"
head -n 5 /sdcard/plf110-crc-test.txt
echo "校验（应看到 __crc_module_layout 等）:"
grep -c "__crc_" /sdcard/plf110-crc-test.txt
grep -E " (linux_banner|__crc_module_layout|__crc_memcpy)$" /sdcard/plf110-crc-test.txt
