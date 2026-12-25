#!/system/bin/sh
# ===========================================================================
#  PLF110 旧模块清理修复 v1.3 · post-fs-data 阶段（以 root 执行）
#
#  只做一件事：检测并删除【本项目早期发布的】两个模块目录：
#      plf110_144         早期独立内核模块（卡片名「PLF110 144Hz 屏超频…1.4-c60」）
#      plf110_144_unlock  早期独立档位同步模块（v6.2 / v6.3）
#  这两个包的 module.prop 带 UTF-8 BOM 与 CRLF 行尾，部分 KernelSU / SukiSU
#  管理器解析它时会在渲染卡片 / 执行卸载时崩溃，所以连目录一起删掉最干脆。
#
#  为什么还要核对内容：
#  原作者「可怜不可怜yya」那版 144Hz 包的 id 恰好也是 plf110_144，与本项目老内核
#  模块同 id。删除前先看 module.prop 里有没有本项目的特征（Lonix / 144Hz / 屏超频），
#  有才删 —— 这样不会误删原作者或其它作者的同名目录。
#
#  安全边界：只查这两个固定目录名；只删内容确认属于本项目的；不修改任何文件；
#  不卸载任何东西；删除失败或跳过都只记日志，不影响开机。
# ===========================================================================
MD=/data/adb/modules
MU=/data/adb/modules_update
REP=/data/adb/plf110_repair_report.txt
IDS="plf110_144 plf110_144_unlock"

: > "$REP" 2>/dev/null
log() { echo "$*" >> "$REP" 2>/dev/null; }

is_ours() {
  p="$1"
  [ -f "$p" ] || return 1
  grep -q "Lonix" "$p" 2>/dev/null && return 0
  grep -q "144Hz" "$p" 2>/dev/null && return 0
  grep -q "屏超频" "$p" 2>/dev/null && return 0
  return 1
}

log "PLF110 旧模块清理修复 v1.3"
log "时间: $(date '+%Y-%m-%d %H:%M:%S')"
log ""
log "[1] 检测并删除本项目早期发布的两个模块目录"

found=0
for id in $IDS; do
  for base in "$MD" "$MU"; do
    d="$base/$id"
    [ -d "$d" ] || continue
    found=1
    p="$d/module.prop"
    if is_ours "$p"; then
      log "  识别到本项目的旧模块: $d"
      rm -rf "$d" 2>/dev/null
      if [ -d "$d" ]; then
        log "          -> 删除失败（可能没有写权限），请用文件管理器手动删除该目录"
      else
        log "          -> 已删除"
      fi
    else
      if [ -f "$p" ]; then
        log "  跳过: $d"
        log "          (目录名相同，但 module.prop 里没有本项目特征，可能属于原作者/他人，未删除)"
      else
        log "  跳过: $d"
        log "          (目录内没有 module.prop，无法确认归属，未删除)"
      fi
    fi
  done
done
[ "$found" = "0" ] && log "  (没有找到这两个模块目录：可能已经删掉了)"

log ""
log "[2] 删除后仍存在的模块（仅供参考，本包不会动它们）"
for d in "$MD"/*/; do
  p="$d/module.prop"
  [ -f "$p" ] || continue
  n=$(sed -n "s/^name=//p" "$p" | head -1)
  v=$(sed -n "s/^version=//p" "$p" | head -1)
  log "  $(basename "$d") | $n | $v"
done
log ""
log "[3] post-fs-data 阶段完成。service 阶段会输出报告到 /sdcard 并移除本修复包。"
exit 0
