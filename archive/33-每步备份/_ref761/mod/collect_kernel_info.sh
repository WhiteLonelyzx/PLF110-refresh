#!/system/bin/sh
# ===========================================================================
#  为「另一个内核版本」适配本项目 —— 一键收集所需材料
#  用法（root 终端）： sh /data/adb/modules/plf110_refresh/collect_kernel_info.sh
#  产物：/sdcard/PLF110-新内核适配材料/（打包发给作者即可）
#
#  原理：内核在加载模块前会校验「模块导入符号的 CRC」，CRC 字节只存在于内核镜像里，
#        而符号地址来自 /proc/kallsyms；两者配对才能解出符号 CRC。
#        注意 kptr_restrict=2 时 kallsyms 地址会被打成 0，本脚本会临时解除再还原。
# ===========================================================================
MOD=/data/adb/modules/plf110_refresh
OUT=/sdcard/PLF110-新内核适配材料
LOG=$OUT/说明.txt
mkdir -p "$OUT" 2>/dev/null

{
  echo "=== PLF110 新内核适配材料 ==="
  date "+采集时间: %Y-%m-%d %H:%M:%S"
  echo "机型     : $(getprop ro.product.model) / $(getprop ro.product.device)"
  echo "系统     : $(getprop ro.build.display.id) [$(getprop ro.build.display.ota)]"
  echo "Android  : $(getprop ro.build.version.release)"
  echo "内核版本 : $(uname -r)"
  echo "KMI 前缀 : $(uname -r | sed "s/-o-g.*//")"
  echo "kptr_restrict(原值): $(cat /proc/sys/kernel/kptr_restrict 2>/dev/null)"
} > "$LOG" 2>&1

# --- 1) 内核配置 ---
if [ -r /proc/config.gz ]; then
  cp /proc/config.gz "$OUT/kernel.config.gz" 2>/dev/null && echo "已保存 kernel.config.gz" >> "$LOG"
fi

# --- 2) kallsyms（关键：必须先解除地址屏蔽，否则地址全为 0）---
KP=/proc/sys/kernel/kptr_restrict
ORIG=$(cat $KP 2>/dev/null)
if [ "$ORIG" != "0" ]; then
  if echo 0 > $KP 2>/dev/null; then
    echo "已临时解除地址屏蔽（kptr_restrict: $ORIG -> 0）" >> "$LOG"
  else
    echo "警告：无法解除地址屏蔽，kallsyms 地址可能全为 0" >> "$LOG"
  fi
fi
cat /proc/kallsyms > "$OUT/kallsyms.txt" 2>/dev/null
LINES=$(wc -l < "$OUT/kallsyms.txt" 2>/dev/null)
ZE=$(head -n 100 "$OUT/kallsyms.txt" 2>/dev/null | awk '$1=="0000000000000000"' | wc -l)
echo "kallsyms.txt: $LINES 行，前 100 行中 0 地址 $ZE 行（应为 0）" >> "$LOG"
if [ -n "$ORIG" ]; then echo "$ORIG" > $KP 2>/dev/null && echo "地址屏蔽已还原为 $ORIG" >> "$LOG"; fi

# --- 3) 分区名 ---
ls /dev/block/by-name/ 2>/dev/null | grep -i boot > "$OUT/分区名列表.txt" 2>/dev/null
BOOTPART=$(ls /dev/block/by-name/ 2>/dev/null | grep -m1 -E "^boot_[ab]$")
[ -n "$BOOTPART" ] || BOOTPART=boot_a

# --- 4) 复用诊断脚本 + 适配日志 ---
[ -f "$MOD/collect_info.sh" ] && sh "$MOD/collect_info.sh" >/dev/null 2>&1
[ -f /sdcard/PLF110-诊断信息.txt ] && cp /sdcard/PLF110-诊断信息.txt "$OUT/" 2>/dev/null
[ -f /data/adb/plf110_refresh/adapt.log ] && cp /data/adb/plf110_refresh/adapt.log "$OUT/" 2>/dev/null

{
  echo ""
  echo "=== 还需要手动补两样 ==="
  echo ""
  echo "1) boot.img（必须）—— 内核在这个分区里，作者要用它提取符号 CRC"
  echo "   推荐：直接从你的官方固件包 / 线刷包里取 boot.img，复制进这个文件夹"
  echo "   有 root 也可以现场导出（分区名见 分区名列表.txt）："
  echo "       su -c 'dd if=/dev/block/by-name/$BOOTPART of=$OUT/boot.img'"
  echo ""
  echo "2) 如果你自己在编译内核：把 Module.symvers 与 .config 一起发来，"
  echo "   有这两样可以省掉 boot.img（Module.symvers 里直接带符号 CRC）。"
  echo ""
  echo "最后：把整个「PLF110-新内核适配材料」文件夹打包发回给作者。"
  echo "切记：这是私有材料，不要公开发布（boot.img 可能含你的设备信息）。"
} >> "$LOG" 2>&1

echo "已生成目录：$OUT"
echo ""
echo "本次采集到："
ls -l "$OUT"
echo ""
echo "还需手动补：boot.img（或自编内核的 Module.symvers + .config）"
echo "详情见：$LOG"
