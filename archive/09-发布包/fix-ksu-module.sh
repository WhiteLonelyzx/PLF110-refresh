#!/system/bin/sh
# ===========================================================================
#  修复「KernelSU / SukiSU 管理器一划到某个模块就闪退、点卸载也闪退」
#
#  原因：该模块的 module.prop 开头多了一段不可见字节（UTF-8 BOM，会让解析器
#        读不出 id），并且是 Windows 换行（每行末尾多一个 CR）。部分管理器
#        版本解析失败后，一渲染那张卡片或执行卸载就崩溃；清管理器数据无效，
#        因为坏文件还在磁盘上。
#
#  用法（root 终端）：
#      sh fix-ksu-module.sh              体检并修复全部模块的 module.prop
#      sh fix-ksu-module.sh del <模块id>  直接删除该模块目录（5 秒倒计时）
#
#  修复前会把原文件备份到 /data/adb/plf110_prop_backup/
#  本脚本只用 POSIX sh 语法，Android 自带 sh 即可运行。
# ===========================================================================
MD=/data/adb/modules
MU=/data/adb/modules_update
BAK=/data/adb/plf110_prop_backup

fix_one() {
  p="$1/module.prop"
  [ -f "$p" ] || return 0
  id=$(basename "$1")
  b=$(od -An -tu1 -N3 "$p" 2>/dev/null | awk '{print $1" "$2" "$3}')
  sz1=$(wc -c < "$p" 2>/dev/null)
  sz2=$(tr -d '\r' < "$p" 2>/dev/null | wc -c)
  need=0
  [ "$b" = "239 187 191" ] && need=1
  [ "$sz1" != "$sz2" ] && need=1
  if [ "$need" = "0" ]; then
    echo "  OK     $id   (no BOM / LF)"
    return 0
  fi
  mkdir -p "$BAK" 2>/dev/null
  cp "$p" "$BAK/$id.module.prop.bak" 2>/dev/null
  if [ "$b" = "239 187 191" ]; then
    tail -c +4 "$p" > "$p.tmp" && mv "$p.tmp" "$p"
  fi
  if [ "$sz1" != "$sz2" ]; then
    tr -d '\r' < "$p" > "$p.tmp" && mv "$p.tmp" "$p"
  fi
  echo "  FIXED  $id   (backup: $BAK/$id.module.prop.bak)"
}

A="$1"
T="$2"

if [ "$A" = "del" ]; then
  if [ -z "$T" ]; then
    echo "usage: sh fix-ksu-module.sh del <module-id>"
    exit 1
  fi
  echo "will delete:"
  echo "  $MD/$T"
  echo "  $MU/$T"
  echo "press Ctrl+C within 5 seconds to cancel ..."
  sleep 5
  rm -rf "$MD/$T" "$MU/$T" 2>/dev/null
  echo "deleted. reboot the phone, then open the manager."
  exit 0
fi

echo "=== check & repair module.prop ==="
for d in "$MD"/*/; do
  [ -d "$d" ] && fix_one "$d"
done
for d in "$MU"/*/; do
  [ -d "$d" ] && fix_one "$d"
done
echo ""
echo "=== modules after repair ==="
for d in "$MD"/*/; do
  p="$d/module.prop"
  [ -f "$p" ] || continue
  n=$(sed -n "s/^name=//p" "$p" | head -1)
  v=$(sed -n "s/^version=//p" "$p" | head -1)
  echo "  $(basename "$d")  |  $n  |  $v"
done
echo ""
echo "done. force-stop the KernelSU/SukiSU manager, then reopen it."
