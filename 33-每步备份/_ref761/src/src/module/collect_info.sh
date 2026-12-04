#!/system/bin/sh
# 一键收集诊断信息（v7.3）
# 用法：手机 root 下执行 sh collect_info.sh
# 产物：/sdcard/PLF110-诊断信息.txt（发给作者即可）
STATE=/data/adb/plf110_refresh
OUT=/sdcard/PLF110-诊断信息.txt
SYS=/sys/module/plf110_144_mode/parameters

{
  echo "=== PLF110 诊断信息（v7.3）==="
  date '+采集时间: %Y-%m-%d %H:%M:%S'
  echo ""
  echo "--- 设备与系统 ---"
  echo "型号      : $(getprop ro.product.model) / $(getprop ro.product.device)"
  echo "系统版本  : $(getprop ro.build.display.id)  [$(getprop ro.build.display.ota)]"
  echo "Android   : $(getprop ro.build.version.release)"
  echo "内核版本  : $(uname -r)"
  echo "KMI 前缀  : $(uname -r | sed 's/-o-g.*//')"
  echo ""
  echo "--- 面板驱动 ---"
  echo "本机已加载的面板相关内核模块（用来判断是哪块屏）："
  for m in /sys/module/*panel*; do
    [ -d "$m" ] || continue
    n=$(basename "$m")
    r=$(cat "$m/refcnt" 2>/dev/null)
    echo "    $n  (refcnt=$r)"
  done
  echo "  注：这些 .ko 运行时不在文件系统里（只在 vendor_boot ramdisk 中）。"
  echo "  v7.3 起面板结构偏移由模块开机自动推导，不再需要您提供该文件。"
  echo "  顺手在常见路径找一下（找不到属正常）："
  hit=0
  for p in /vendor/lib/modules /vendor_dlkm/lib/modules /odm/lib/modules /lib/modules; do
    [ -d "$p" ] || continue
    for f in "$p"/*panel*.ko; do
      [ -f "$f" ] || continue
      echo "    $f  $(stat -c%s "$f" 2>/dev/null) 字节"
      hit=1
    done
  done
  [ "$hit" = "0" ] && echo "    （未找到 .ko 文件）"
  echo ""
  echo "--- 面板结构自动适配（v7.3）---"
  echo "kptr_restrict       : $(cat /proc/sys/kernel/kptr_restrict 2>/dev/null)"
  if [ -r /proc/config.gz ]; then
    KALL="$( (gzip -dc /proc/config.gz 2>/dev/null || cat /proc/config.gz) | grep -m1 '^CONFIG_KALLSYMS_ALL=' )"
    MODV="$( (gzip -dc /proc/config.gz 2>/dev/null || cat /proc/config.gz) | grep -m1 '^CONFIG_MODVERSIONS=' )"
    FRCL="$( (gzip -dc /proc/config.gz 2>/dev/null || cat /proc/config.gz) | grep -m1 '^CONFIG_MODULE_FORCE_LOAD=' )"
  fi
  echo "内核配置            : ${KALL:-CONFIG_KALLSYMS_ALL=?} ${MODV:-} ${FRCL:-CONFIG_MODULE_FORCE_LOAD=未设置}"
  echo "kallsyms 里的面板符号（地址已隐去，只列类型/名字/模块）："
  grep -E " t (lcm_get_modes|get_mode_enum|mtk_panel_ext_param_set|panel_doze_enable|panel_doze_disable)(" /proc/kallsyms 2>/dev/null | awk '{ print "    " $2 " " $3 " " $NF }' | sort -u | head -n 30
  echo "模块收到的候选      : $(head -1 "$SYS/panel_flavors" 2>/dev/null)"
  echo "adapt.log 尾部:"
  if [ -f "$STATE/adapt.log" ]; then tail -n 12 "$STATE/adapt.log" | sed 's/^/    /'; else echo "    （无）"; fi
  echo ""
  echo "--- 本模块状态 ---"
  echo "选中的 ko : $(cat $STATE/ko_path 2>/dev/null)"
  echo "autoload  : $(tail -2 $STATE/autoload.log 2>/dev/null | tr '\n' ' | ')"
  echo "sync 日志 : $(tail -2 $STATE/sync.log 2>/dev/null | tr '\n' ' | ')"
  if [ -e "$SYS/status" ]; then
    echo "模块 status:"
    sed 's/^/    /' "$SYS/status"
  else
    echo "模块 status: （内核模块未加载）"
  fi
  echo ""
  echo "--- 环境 ---"
  echo "Root      : $(su -c id 2>/dev/null | head -1)"
  echo "KernelSU  : $(ls /data/adb/ksu 2>/dev/null | tr '\n' ' ')"
  echo "已装模块  : $(ls /data/adb/modules 2>/dev/null | tr '\n' ' ')"
  echo ""
  echo "=== 如需支持其他内核版本 ==="
  echo "最简单：执行模块目录里的 collect_kernel_info.sh（v7.3 新增），它会把"
  echo "        解除地址屏蔽后的 kallsyms、内核配置、诊断信息一起放进"
  echo "        /sdcard/PLF110-新内核适配材料/，再手动补一个 boot.img 即可。"
  echo "要点：kallsyms 只提供符号地址，CRC 字节在内核镜像里，两者必须配对；"
  echo "      若你在自己编译内核，给 Module.symvers + .config 就能省掉 boot.img。"
  echo "说明：面板驱动的结构偏移 v7.3 起由模块开机自动推导（见上面适配一栏），"
  echo "      已不再需要 vendor_boot.img / 面板 .ko。"
} > "$OUT" 2>&1

echo "已生成：$OUT"
echo "（如需支持其他内核，建议再执行：cat /proc/kallsyms > /sdcard/kallsyms.txt）"
