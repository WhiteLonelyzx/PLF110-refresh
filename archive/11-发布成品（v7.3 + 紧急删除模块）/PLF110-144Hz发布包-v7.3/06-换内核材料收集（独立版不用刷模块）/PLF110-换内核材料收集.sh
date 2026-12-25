#!/system/bin/sh
# ===========================================================================
#  PLF110 换内核 / 换固件 适配材料收集（独立版）
#
#  · 不需要先刷任何模块，脚本自带全部逻辑（只要 root）
#  · 用法（root 终端）：
#        sh /sdcard/PLF110-换内核材料收集.sh
#  · 产物：
#        /sdcard/PLF110-换内核材料/            采集到的全部文件
#        /sdcard/PLF110-换内核材料.tar.gz      打包好，直接发作者
#  · 作者还需要的最后一样：boot.img（脚本会给出导出命令；自编内核者可用 Module.symvers 代替）
# ===========================================================================
OUT=/sdcard/PLF110-换内核材料
LOG=$OUT/说明.txt
MOD=/data/adb/modules/plf110_refresh
KP=/proc/sys/kernel/kptr_restrict

rm -rf "$OUT" 2>/dev/null
mkdir -p "$OUT" 2>/dev/null || { echo "无法写入 /sdcard，请检查存储权限"; exit 1; }

{
  echo "=== PLF110 换内核 / 换固件 适配材料 ==="
  date "+采集时间: %Y-%m-%d %H:%M:%S"
  echo "机型      : $(getprop ro.product.model) / $(getprop ro.product.device)"
  echo "系统      : $(getprop ro.build.display.id) [$(getprop ro.build.display.ota)]"
  echo "Android   : $(getprop ro.build.version.release)"
  echo "内核版本  : $(uname -r)"
  echo "KMI 前缀  : $(uname -r | sed 's/-o-g.*//')"
  if [ -d "$MOD" ]; then echo "本项目模块: 已安装"; else echo "本项目模块: 未安装（不影响本脚本采集）"; fi
  echo ""
  echo "=== 内核关键配置 ==="
} > "$LOG" 2>&1

CFG=""
if [ -r /proc/config.gz ]; then
  cp /proc/config.gz "$OUT/kernel.config.gz" 2>/dev/null
  CFG=$(gzip -dc /proc/config.gz 2>/dev/null)
  for k in CONFIG_MODVERSIONS CONFIG_MODULE_FORCE_LOAD CONFIG_KALLSYMS CONFIG_KALLSYMS_ALL CONFIG_MODULE_SIG CONFIG_MODULE_SIG_FORCE CONFIG_PROC_KCORE CONFIG_KPROBES CONFIG_MODULE_UNLOAD CONFIG_STRICT_MODULE_RWX; do
    v=$(echo "$CFG" | grep -m1 "^$k=" 2>/dev/null)
    [ -n "$v" ] || v="$k = 未设置/未编译"
    echo "  $v" >> "$LOG"
  done
else
  echo "  (没有 /proc/config.gz，作者会从 boot.img 里的 IKCONFIG 提取)" >> "$LOG"
fi

# ---- kallsyms（关键：临时解除地址屏蔽，读完立刻还原）----
ORIG=$(cat $KP 2>/dev/null)
UNMASKED=0
if [ "$ORIG" != "0" ]; then
  echo 0 > $KP 2>/dev/null && UNMASKED=1
fi
cat /proc/kallsyms > "$OUT/kallsyms.txt" 2>/dev/null
LINES=$(wc -l < "$OUT/kallsyms.txt" 2>/dev/null)
ZERO=$(head -n 200 "$OUT/kallsyms.txt" 2>/dev/null | awk '$1=="0000000000000000"' | wc -l)
if [ "$UNMASKED" = "1" ]; then echo "$ORIG" > $KP 2>/dev/null; fi
{
  echo ""
  echo "=== kallsyms（符号地址表）==="
  echo "  行数: $LINES"
  echo "  前 200 行中 0 地址行数: $ZERO   <<< 必须是 0，否则这份数据作者无法使用"
  echo "  kptr_restrict 原值: $ORIG  临时解除: $UNMASKED (1=已解除并还原)"
} >> "$LOG"

# ---- 面板相关符号（隐去地址，只留符号名 + 模块名）----
awk '$2=="t" && ($3=="lcm_get_modes" || $3=="get_mode_enum" || $3=="mtk_panel_ext_param_set" || $3=="panel_doze_enable" || $3=="panel_doze_disable") { m=$NF; gsub(/[][]/,"",m); print "  " $3 "   [" m "]" }' "$OUT/kallsyms.txt" 2>/dev/null | sort -u > "$OUT/面板符号清单.txt"
{
  echo ""
  echo "=== 面板驱动符号清单（已隐去地址）==="
} >> "$LOG"
if [ -s "$OUT/面板符号清单.txt" ]; then
  cat "$OUT/面板符号清单.txt" >> "$LOG"
  echo "  (含 lcm_get_modes 即说明 v7.3 的开机自动适配可用)" >> "$LOG"
else
  echo "  (没找到：该内核可能没开 CONFIG_KALLSYMS_ALL → 需要额外提供 vendor_boot.img)" >> "$LOG"
fi

# ---- 已加载的面板模块 + 文件系统里能找到的面板 .ko ----
{
  echo ""
  echo "=== 已加载的面板相关模块 ==="
  grep -i panel /proc/modules 2>/dev/null | awk '{print "  " $1 "  refcnt=" $3}' | head -20
  echo ""
  echo "=== 文件系统里能找到的面板 .ko（通常没有，属正常）==="
} >> "$LOG"
FOUND=0
for p in /vendor/lib/modules /vendor_dlkm/lib/modules /odm/lib/modules /lib/modules; do
  [ -d "$p" ] || continue
  for f in "$p"/*panel*.ko; do
    [ -f "$f" ] || continue
    FOUND=1
    echo "  $f  $(wc -c < "$f" 2>/dev/null) 字节" >> "$LOG"
  done
done
[ "$FOUND" = "0" ] && echo "  （未找到，正常：面板驱动在 vendor_boot ramdisk 里）" >> "$LOG"

# ---- 分区名 + boot.img 导出提示 ----
ls /dev/block/by-name/ 2>/dev/null | grep -i boot > "$OUT/分区名列表.txt"
BOOTPART=$(grep -m1 -E '^boot_[ab]$' "$OUT/分区名列表.txt" 2>/dev/null)
[ -n "$BOOTPART" ] || BOOTPART=boot_a

# ---- 若装了本项目模块，顺带把它的诊断也带上（可选，不依赖）----
if [ -d "$MOD" ] && [ -f "$MOD/collect_info.sh" ]; then
  sh "$MOD/collect_info.sh" >/dev/null 2>&1
  [ -f /sdcard/PLF110-诊断信息.txt ] && cp /sdcard/PLF110-诊断信息.txt "$OUT/" 2>/dev/null
fi
[ -f /data/adb/plf110_refresh/adapt.log ] && cp /data/adb/plf110_refresh/adapt.log "$OUT/" 2>/dev/null

{
  echo ""
  echo "=== 最后还需要你补一个 boot.img（作者必需）==="
  echo "  方式一（推荐）：从你的官方固件包 / 线刷包里取出 boot.img，复制进这个文件夹"
  echo "  方式二（root 现场导出，分区名见 分区名列表.txt）："
  echo "     su -c 'dd if=/dev/block/by-name/$BOOTPART of=$OUT/boot.img'"
  echo ""
  echo "  为什么要它：kallsyms 只提供符号【地址】，而『模块导入符号的 CRC』字节"
  echo "  只存在于内核镜像里 —— 两者配对才能解出来，缺一个都编不出能加载的 .ko。"
  echo "  如果你是自己编译内核：把 Module.symvers 与 .config 发来即可，不用 boot.img。"
  echo ""
  echo "=== 发送说明 ==="
  echo "  把整个 PLF110-换内核材料 文件夹（或同目录的 .tar.gz）发给作者。"
  echo "  这些是私密材料，请不要公开发布（boot.img 可能含你的设备信息）。"
} >> "$LOG" 2>&1

# ---- 打包 ----
cd /sdcard 2>/dev/null
rm -f /sdcard/PLF110-换内核材料.tar /sdcard/PLF110-换内核材料.tar.gz 2>/dev/null
if command -v tar >/dev/null 2>&1; then
  tar cf /sdcard/PLF110-换内核材料.tar PLF110-换内核材料 2>/dev/null
  if [ -f /sdcard/PLF110-换内核材料.tar ] && command -v gzip >/dev/null 2>&1; then
    gzip -f /sdcard/PLF110-换内核材料.tar 2>/dev/null
  fi
fi

echo "已生成：$OUT"
ls -l "$OUT"
echo ""
if [ -f /sdcard/PLF110-换内核材料.tar.gz ]; then
  echo "打包文件：/sdcard/PLF110-换内核材料.tar.gz"
elif [ -f /sdcard/PLF110-换内核材料.tar ]; then
  echo "打包文件：/sdcard/PLF110-换内核材料.tar"
fi
echo "还需手动补：boot.img（或自编内核的 Module.symvers + .config）"
echo "详情见：$OUT/说明.txt"
