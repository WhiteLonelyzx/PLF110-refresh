#!/system/bin/sh
# PLF110 面板结构偏移自动推导 —— 让模块"刷入即用"地适配不同固件版本
#
# 为什么需要：模块要 hook 的面板函数（get_mode_enum / mtk_panel_ext_param_set /
# panel_doze_enable / panel_doze_disable）与锚点 lcm_get_modes 在同一个 ELF 段里，
# 所以只需要它们相对锚点的"段内偏移"。这些偏移只由厂商怎么编译面板 .ko 决定，
# 与内核模块加载布局无关；但不同固件的面板 .ko 可能重排函数，硬编码偏移就会失效
# （表现为 verified=0、模块只读不写、144 档不生效）。
#
# 怎么做：本内核 CONFIG_KALLSYMS_ALL=y，面板驱动里的 static 函数会带着模块名出现
# 在 /proc/kallsyms（形如 "ffffffd5…  t get_mode_enum   [aa600_p_3_a0025_vdo_panel]"）。
# kptr_restrict=2 时地址被打成全 0，所以这里临时置 0 读一次，读完立刻恢复原值。
# 推导出的候选交给内核模块，模块再用内核自己的 ext->funcs 指针对照，只认匹配的那组
# ——所以给错候选也不会乱改显示，最多保持只读。
#
# 用法：
#   sh panel_adapt.sh         重新扫描 kallsyms，输出 insmod 参数并刷新缓存
#   sh panel_adapt.sh cached  只回显缓存（不扫 kallsyms）
# 输出（stdout 一行，也写入状态目录）：
#   panel_flavors=7ac,1d68,998,bc8;754,2040,940,b70
set -u
STATE=/data/adb/plf110_refresh
OUT="$STATE/panel_flavors.args"
LOG="$STATE/adapt.log"
KS=/proc/kallsyms
KP=/proc/sys/kernel/kptr_restrict
SYMS="$STATE/panel_syms.tmp"
mkdir -p "$STATE" 2>/dev/null

log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }
sanitize() { echo "$1" | tr -cd 'a-zA-Z0-9_=,;'; }

cached() {
  [ -s "$OUT" ] || return 1
  sanitize "$(head -n 1 "$OUT" 2>/dev/null)"
}

if [ "${1:-}" = "cached" ]; then
  cached
  exit 0
fi

# 1) 临时解除地址屏蔽（读完必还原）
ORIG="$(cat "$KP" 2>/dev/null)"
UNMASKED=0
if [ "$ORIG" != "0" ]; then
  if echo 0 > "$KP" 2>/dev/null; then
    UNMASKED=1
  else
    log "WARN kptr_restrict=$ORIG 无法临时解除 -> 沿用缓存/内建表"
    cached && exit 0
    exit 1
  fi
fi

# 2) 一次遍历 kallsyms，收集每个面板模块的 5 个符号地址
awk '$2=="t" {
    m=$NF; gsub(/[][]/,"",m);
    if ($3=="lcm_get_modes") base[m]=$1;
    else if ($3=="get_mode_enum") sym[m ",enum"]=$1;
    else if ($3=="mtk_panel_ext_param_set") sym[m ",set"]=$1;
    else if ($3=="panel_doze_enable") sym[m ",en"]=$1;
    else if ($3=="panel_doze_disable") sym[m ",dis"]=$1;
  }
  END {
    for (m in base)
      if ((m ",enum") in sym && (m ",set") in sym && (m ",en") in sym && (m ",dis") in sym)
        print m, base[m], sym[m ",enum"], sym[m ",set"], sym[m ",en"], sym[m ",dis"];
  }' "$KS" > "$SYMS" 2>/dev/null

# 3) 算偏移（十六进制减法在本 shell 内可用）
# 两轮处理：本机面板族（aa600*）排在前面，其他面板模块作为后备候选 ——
# 顺序只影响候选优先级，模块最终仍以内核 ext->funcs 指针为准做交叉校验。
LIST=""
for PASS in aa600 other; do
while read -r MOD A E S N D; do
  case "$MOD" in
  aa600*)
    [ "$PASS" = "aa600" ] || continue
    ;;
  *)
    [ "$PASS" = "other" ] || continue
    ;;
  esac
  [ -n "$MOD" ] || continue
  [ -n "$A" ] && [ -n "$E" ] && [ -n "$S" ] && [ -n "$N" ] && [ -n "$D" ] || continue
  ds=$((0x$S - 0x$A)); de=$((0x$E - 0x$A))
  dn=$((0x$N - 0x$A)); dd=$((0x$D - 0x$A))
  if [ "$ds" -le 0 ] || [ "$de" -le 0 ] || [ "$dn" -le 0 ] || [ "$dd" -le 0 ]; then
    log "skip $MOD (偏移异常 set=$ds enum=$de en=$dn dis=$dd)"
    continue
  fi
  G="$(printf '%x,%x,%x,%x' "$ds" "$de" "$dn" "$dd")"
  case ";$LIST;" in *";$G;"*) continue ;; esac
  LIST="$LIST$G;"
  log "ok $MOD set=+0x$(printf '%x' "$ds") enum=+0x$(printf '%x' "$de") en=+0x$(printf '%x' "$dn") dis=+0x$(printf '%x' "$dd")"
done < "$SYMS"
done
rm -f "$SYMS" 2>/dev/null

# 4) 还原地址屏蔽
if [ "$UNMASKED" = "1" ] && [ -n "$ORIG" ]; then
  echo "$ORIG" > "$KP" 2>/dev/null
fi

LIST="${LIST%;}"
if [ -n "$LIST" ]; then
  LINE="panel_flavors=$LIST"
  printf '%s\n' "$LINE" > "$OUT.tmp" 2>/dev/null && mv "$OUT.tmp" "$OUT" 2>/dev/null
  log "候选写入缓存：$LINE"
  echo "$LINE"
else
  log "未找到候选（面板模块未加载或符号被隐藏）-> 模块使用内建表"
  cached
fi
exit 0
