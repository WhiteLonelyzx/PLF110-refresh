#!/system/bin/sh
# PLF110 v7.5.3 —— 动效帧率补丁：关掉「动画/滑动时把面板压到 120」的厂商特性
#
# 依据（反编译自本机 system_server 的 com.oplus.dynamicframerate.OplusDynamicFrameRateRUS）：
#   · 系统份 /my_product/etc/sys_dynamic_frame_config.xml（只读，version=20250208）
#   · 数据份 /data/oplus/os/sys_dynamic_frame_config.xml（可写；框架比 version，data >= sys 就用 data）
#   · 文件里 80 个 <item> 全是 targetFramerate="120" enable="true"：视图/窗口动画、列表 fling、
#     输入法进出、弹窗…这些场景框架会把目标帧率压到 120 —— 对 144/165 档就是「一有动画就掉档 + 一次模式重设」
#   · isFrameRateValid() 只认 120 和 90 → 【绝对不能】把 targetFramerate 改成 144/165，
#     那样 parseXml 会整份失败（config format error），特性反而回到默认值
#   · <enable>false</enable> 时框架在 preBindApplication 里直接 return（不注入 anim_frame_control_config）
#   · 重读：广播 oplus.intent.action.ROM_UPDATE_CONFIG_SUCCESS + ROM_UPDATE_CONFIG_LIST=sys_dynamic_frame_config
#
# 用法：
#   sh dynframe.sh status          看两份文件 / 生效情况 / 当前值
#   sh dynframe.sh apply           推荐：整特性关闭（version 提升 + enable=false + isOpen=0）
#   sh dynframe.sh apply-items     温和版：保留总开关，只把 80 个 item 的 enable 关掉
#   sh dynframe.sh thermal <N>     改温控阈值（默认 47 摄氏度，取值 30-90）
#   sh dynframe.sh revert          还原（有备份回备份，否则删数据份）
#   sh dynframe.sh auto            开机调用（模块目录有 dynframe 标记时才 apply）
M=/data/adb/modules/plf110_refresh
ST=/data/adb/plf110_refresh
DF_SYS=/my_product/etc/sys_dynamic_frame_config.xml
DF_DST=/data/oplus/os/sys_dynamic_frame_config.xml
DF_BAK=$ST/dynframe.databak
TMP=$ST/dynframe.tmp
LOG=$ST/autoload.log
mkdir -p "$ST" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') dynframe: $*" >> "$LOG" 2>/dev/null; }
ver() { grep -o '<version>[0-9]*' "$1" 2>/dev/null | head -1 | tr -cd '0-9'; }
effective() {
  s=$(ver "$DF_SYS"); d=$(ver "$DF_DST")
  if [ -f "$DF_DST" ] && [ -n "$d" ] && { [ -z "$s" ] || [ "$d" -ge "$s" ]; }; then echo data
  elif [ -f "$DF_SYS" ]; then echo sys
  else echo none; fi
}
patched() { [ -f "$DF_DST" ] && grep -q '<version>20990101' "$DF_DST" 2>/dev/null && grep -q '<enable>false</enable>' "$DF_DST" 2>/dev/null; }
items_off() { [ -f "$DF_DST" ] && grep -q '<version>20990101' "$DF_DST" 2>/dev/null && [ "$(grep -c 'enable="true"' "$DF_DST" 2>/dev/null)" = "0" ]; }

do_status() {
  echo "=== 动效帧率（sys_dynamic_frame_config）状态 ==="
  echo "系统份: $([ -f $DF_SYS ] && echo 有 || echo 无)  version=$(ver $DF_SYS)"
  echo "数据份: $([ -f $DF_DST ] && echo 有 || echo 无)  version=$(ver $DF_DST)"
  echo "框架实际会读: $(effective)   （规则：数据份存在且 version >= 系统份 → 用数据份）"
  L="$DF_DST"; [ -f "$L" ] || L="$DF_SYS"
  if [ -f "$L" ]; then
    echo "当前这一份: $L"
    echo "  isOpen=$(grep -o '<isOpen>[0-9]*' $L | head -1 | tr -cd '0-9')  总开关=$(grep -o '<enable>[a-z]*' $L | head -1 | tr -cd 'a-z')  温控=$(grep -o '<thermalLimit>[0-9]*' $L | head -1 | tr -cd '0-9') 摄氏度"
    echo "  item 总数=$(grep -c '<item ' $L)  其中 enable=true: $(grep -c 'enable="true"' $L)   targetFramerate=120 的: $(grep -c 'targetFramerate="120"' $L)"
  fi
  if patched; then echo "补丁状态: 已关闭（整特性：enable=false + isOpen=0）";
  elif items_off; then echo "补丁状态: 已关闭（温和版：逐 item 关闭）";
  else echo "补丁状态: 未打（厂商默认 = 动画/滑动时压到 120）"; fi
  echo "开机自动: $([ -f $M/dynframe ] && echo 开 || echo 关)   备份: $([ -f $DF_BAK ] && echo 有 || echo 无)"
  [ -f "$DF_DST" ] && echo "SELinux: $(ls -Z $DF_DST 2>/dev/null | awk '{print $1}')"
}

do_reload() {
  am broadcast -a oplus.intent.action.ROM_UPDATE_CONFIG_SUCCESS --esa ROM_UPDATE_CONFIG_LIST sys_dynamic_frame_config >/dev/null 2>&1
  log "reload: ROM_UPDATE_CONFIG_LIST=sys_dynamic_frame_config"
}

do_apply() {
  MODE="$1"
  [ -f "$DF_SYS" ] || { echo "找不到系统份 $DF_SYS —— 本次不动任何东西"; log "apply: 无系统份"; return 1; }
  if [ "$MODE" = "items" ]; then
    items_off && { echo "已是温和版（item 全关）"; return 0; }
  else
    patched && { echo "补丁已生效（整特性关闭）"; return 0; }
  fi
  if [ ! -f "$ST/dynframe.saved" ]; then
    if [ -f "$DF_DST" ]; then cp -f "$DF_DST" "$DF_BAK" 2>/dev/null; echo "data_existed=1" > "$ST/dynframe.saved";
    else echo "data_existed=0" > "$ST/dynframe.saved"; fi
  fi
  BASE="$DF_SYS"
  if [ "$(effective)" = "data" ]; then BASE="$DF_DST"; fi
  sed -e 's#<version>[0-9]*#<version>20990101#' "$BASE" > "$TMP.1" || return 1
  if [ "$MODE" = "items" ]; then
    sed -e 's#enable="true"#enable="false"#g' "$TMP.1" > "$TMP.2"
  else
    sed -e 's#<enable>true</enable>#<enable>false</enable>#' -e 's#<isOpen>1</isOpen>#<isOpen>0</isOpen>#' "$TMP.1" > "$TMP.2"
  fi
  if [ ! -s "$TMP.2" ] || ! grep -q '<version>20990101' "$TMP.2"; then
    echo "生成/校验未通过 -> 本次【不写入】（原文件未动）"; rm -f "$TMP.1" "$TMP.2"; return 1
  fi
  if [ "$MODE" = "items" ]; then
    if [ "$(grep -c 'enable="true"' "$TMP.2")" != "0" ]; then echo "item 未全部关闭 -> 不写入"; rm -f "$TMP.1" "$TMP.2"; return 1; fi
  else
    if ! grep -q '<enable>false</enable>' "$TMP.2" || ! grep -q 'targetFramerate="120"' "$TMP.2"; then
      echo "结构校验未通过 -> 不写入"; rm -f "$TMP.1" "$TMP.2"; return 1
    fi
  fi
  mkdir -p /data/oplus/os 2>/dev/null
  cp -f "$TMP.2" "$DF_DST" || { rm -f "$TMP.1" "$TMP.2"; return 1; }
  chmod 644 "$DF_DST" 2>/dev/null; chown 1000:1000 "$DF_DST" 2>/dev/null
  restorecon -F "$DF_DST" >/dev/null 2>&1
  rm -f "$TMP.1" "$TMP.2"
  date '+%Y-%m-%d %H:%M:%S' > "$ST/dynframe.done" 2>/dev/null
  log "apply($MODE): base=$BASE -> $DF_DST"
  do_reload
  echo "已写入 $DF_DST（$MODE）并广播重读。验证：sh dynframe.sh status"
}

do_thermal() {
  N=$(echo "$1" | tr -cd '0-9')
  if [ -z "$N" ]; then echo "用法: sh dynframe.sh thermal 47"; return 1; fi
  if [ "$N" -lt 30 ] || [ "$N" -gt 90 ]; then echo "阈值请取 30-90（厂商默认 47）"; return 1; fi
  L="$DF_DST"; [ -f "$L" ] || L="$DF_SYS"
  [ -f "$L" ] || { echo "两份配置都没有"; return 1; }
  sed -e "s#<thermalLimit>[0-9]*#<thermalLimit>$N#" "$L" > "$TMP.3" || return 1
  if ! grep -q "<thermalLimit>$N" "$TMP.3"; then echo "替换失败 -> 不写入"; rm -f "$TMP.3"; return 1; fi
  [ -f "$ST/dynframe.saved" ] || echo "data_existed=0" > "$ST/dynframe.saved"
  mkdir -p /data/oplus/os 2>/dev/null
  cp -f "$TMP.3" "$DF_DST" || { rm -f "$TMP.3"; return 1; }
  chmod 644 "$DF_DST" 2>/dev/null; chown 1000:1000 "$DF_DST" 2>/dev/null
  restorecon -F "$DF_DST" >/dev/null 2>&1
  rm -f "$TMP.3"; log "thermal: $N"; do_reload
  echo "温控阈值已改为 $N 摄氏度（并广播重读）"
}

do_revert() {
  de=$(sed -n 's/^data_existed=//p' "$ST/dynframe.saved" 2>/dev/null)
  if [ -f "$DF_BAK" ]; then cp -f "$DF_BAK" "$DF_DST" 2>/dev/null && echo "已用备份还原: $DF_DST";
  elif [ "$de" = "0" ]; then rm -f "$DF_DST" 2>/dev/null && echo "原本没有数据份 -> 已删除 $DF_DST";
  else rm -f "$DF_DST" 2>/dev/null && echo "没有备份 -> 已删除数据份（框架自动用回系统份）"; fi
  chmod 644 "$DF_DST" 2>/dev/null; chown 1000:1000 "$DF_DST" 2>/dev/null
  rm -f "$DF_BAK" "$ST/dynframe.saved" "$ST/dynframe.done" 2>/dev/null
  do_reload; log "reverted"; echo "已还原，框架重读后回到厂商默认（动画时压到 120）"
}

case "$1" in
  apply) do_apply full ;;
  apply-items|items) do_apply items ;;
  thermal) shift; do_thermal "$1" ;;
  revert|off) do_revert ;;
  auto)
    [ -f "$M/dynframe" ] || exit 0
    do_apply full >/dev/null 2>&1
    exit 0 ;;
  state)
    if patched; then echo off
    elif items_off; then echo items-off
    else echo default; fi ;;
  status|*) do_status ;;
esac
