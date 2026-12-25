#!/system/bin/sh
# vendor144.sh v7.4.10 —— 内置版「让厂商框架自己认 144」+「给会抢档的应用钉档」
#
# 背景（全部来自反编译 ColorOS 框架 com.android.server.wm）：
#   · 框架读两份 refresh_rate_config.xml，取 version 大的那份：
#       /my_product/etc/...（系统份，只读）   /data/system/...（数据份，可写）
#   · 前台应用的「窗口刷新率请求」（PRIORITY_WINDOW_REQUEST）优先级高于系统档位，
#     某个应用请求 120/60 时会把 144 拉走 —— 表现就是「一会儿 144、一会儿 60」。
#   · 框架还会把 min_refresh_rate 强制清零（源码 resetMinRefreshRate：>60 就写回 0），
#     所以「最低档=144」这条路留不住，别指望它。
#
# 本脚本两件事：
#   ① apply  —— 写数据份：version=20990101 + defaultMaxRate=144 / extremeHighEnable=true /
#                highBrightnessRateId=4 / disableViewOverrideDefault=true / support144Hz 名单
#   ② pin    —— 给 pin_list.txt 里的应用加 <item>：
#                rateId="N-N-N-N" disableViewOverride="true" enableWinOverride="false"
#                依据 getWinRefreshRateId()：只有 data.isEnableWinOverride() 为真才采纳窗口请求，
#                置 false 后这些应用固定按 N 档走，不再被它们自己的请求拉走。
#                N 跟随当前档位（4=144 / 3=120 / 1=90 / 2=60）。默认关闭，试验开关。
#
# 用法：
#   sh vendor144.sh status        看状态
#   sh vendor144.sh apply         打 ①（模块开机自动做）
#   sh vendor144.sh pin [N]       打 ②（N 省略时按当前档位；默认名单见 pin_list.txt）
#   sh vendor144.sh pin-off       撤掉 ②
#   sh vendor144.sh revert        全部还原
#   sh vendor144.sh settings      只补 settings 项（开机后 service.sh 调用）

MODDIR=${0%/*}
STATE=/data/adb/plf110_refresh
DST=/data/system/refresh_rate_config.xml
BAK=/data/system/refresh_rate_config.xml.dshbak
MARK=$STATE/vendor144.done
SAVED=$STATE/vendor144.saved
NDONE=$STATE/vendor144.post.done
PINRATE=$STATE/pin.rate
MK=/sys/module/plf110_144_mode/parameters
PINLIST=$MODDIR/pin_list.txt
# 7.5.14：生效名单 = 我们维护的 pin_list.txt + 厂商系统份里所有 disableViewOverride="true" 的包。
# 厂商每版都在扩这个名单（手上两份包：109 -> 142 个），手工同步迟早漏，所以改成运行时生成。
EFFPIN=$STATE/pin.auto.txt
PKGS="com.oplus.launcher com.android.systemui com.android.settings com.android.launcher com.tencent.mm com.tencent.mobileqq com.ss.android.ugc.aweme com.sina.weibo com.xingin.xhs com.zhihu.android com.bilibili.app.in com.taobao.taobao com.jingdong.app.mall com.autonavi.minimap com.baidu.BaiduMap com.tencent.tmgp.sgame com.tencent.tmgp.pubgmhd com.netease.cloudmusic bin.mt.plus.canary bin.mt.plus"
SYS=""
for c in /my_product/etc/refresh_rate_config.xml /system_ext/etc/refresh_rate_config.xml /product/etc/refresh_rate_config.xml /odm/etc/refresh_rate_config.xml /vendor/etc/refresh_rate_config.xml; do
  [ -f "$c" ] && SYS="$c" && break
done
mkdir -p "$STATE" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') vendor144: $*" >> "$STATE/autoload.log" 2>/dev/null; }
patched() { [ -f "$DST" ] && grep -q 'version="20990101"' "$DST" 2>/dev/null; }

# 生成生效名单：① 我们维护的 pin_list.txt ② 系统份里所有 disableViewOverride="true" 的包
# 只收合法包名（防注入 XML），去重排序；条数异常（>4000 或 <20）时退回我们自己的名单。
build_pinlist() {
  TMP1=$STATE/pin.auto.tmp.$$
  : > "$TMP1" 2>/dev/null
  if [ -f "$PINLIST" ]; then
    grep -v '^[[:space:]]*#' "$PINLIST" 2>/dev/null | tr -d '\r' | sed 's/[[:space:]]//g' \
      | grep -E '^[a-zA-Z0-9_][a-zA-Z0-9_.]*$' >> "$TMP1" 2>/dev/null
  fi
  if [ -n "$SYS" ] && [ -f "$SYS" ]; then
    sed -n 's/.*<item[^>]*package="\([^"]*\)"[^>]*disableViewOverride="true"[^>]*>.*/\1/p' "$SYS" >> "$TMP1" 2>/dev/null
    sed -n 's/.*<item[^>]*disableViewOverride="true"[^>]*package="\([^"]*\)"[^>]*>.*/\1/p' "$SYS" >> "$TMP1" 2>/dev/null
  fi
  sort -u "$TMP1" 2>/dev/null | grep -E '^[a-zA-Z0-9_][a-zA-Z0-9_.]*$' > "$EFFPIN" 2>/dev/null
  rm -f "$TMP1" 2>/dev/null
  N=$(grep -c . "$EFFPIN" 2>/dev/null | tr -cd '0-9')
  case "$N" in ''|*[!0-9]*) N=0 ;; esac
  if [ "$N" -lt 20 ] || [ "$N" -gt 4000 ]; then
    log "pinlist: 自动名单条数异常（$N）-> 退回我们自己的名单"
    cp -f "$PINLIST" "$EFFPIN" 2>/dev/null
    N=$(grep -c . "$EFFPIN" 2>/dev/null | tr -cd '0-9')
  fi
  echo "$N"
}

# 从 pin_list.txt 生成 grep -E 正则（忽略 # 注释、空行、行内空白）
pin_regex() {
  LIST=$EFFPIN; [ -s "$LIST" ] || LIST=$PINLIST
  EX=''
  while read -r p; do
    p=$(echo "$p" | tr -d '\r' | sed 's/[[:space:]]//g')
    [ -z "$p" ] && continue
    case "$p" in \#*) continue ;; esac
    case "$p" in bin.mt.plus*) k='bin\.mt\.plus[^"]*' ;; *) k=$(echo "$p" | sed 's/\./\\./g') ;; esac
    if [ -z "$EX" ]; then EX="$k"; else EX="$EX|$k"; fi
  done < "$LIST"
  echo "$EX"
}
pin_count() {
  LIST=$EFFPIN; [ -s "$LIST" ] || LIST=$PINLIST
  n=0
  while read -r p; do
    p=$(echo "$p" | tr -d '\r' | sed 's/[[:space:]]//g')
    [ -z "$p" ] && continue
    case "$p" in \#*) continue ;; esac
    n=$((n+1))
  done < "$LIST"
  echo "$n"
}

do_apply() {
  if [ -z "$SYS" ]; then echo "找不到系统份 refresh_rate_config.xml，本次不动任何东西"; log "apply: 无系统份配置 -> 放弃"; return 1; fi
  if patched; then echo "补丁已是生效状态（version=20990101）"; return 0; fi
  vsys=$(grep -o 'version="[0-9]*"' "$SYS" 2>/dev/null | head -1 | tr -cd '0-9')
  vdat=$(grep -o 'version="[0-9]*"' "$DST" 2>/dev/null | head -1 | tr -cd '0-9')
  if [ ! -f "$BAK" ]; then
    if [ -f "$DST" ]; then cp -f "$DST" "$BAK" 2>/dev/null && echo "data_existed=1" > "$SAVED"; else echo "data_existed=0" > "$SAVED"; fi
  fi
  BASE="$SYS"
  if [ -n "$vdat" ] && [ -n "$vsys" ] && [ "$vdat" -gt "$vsys" ]; then BASE="$DST"; fi
  T=$STATE/vendor144.tmp
  sed -e 's#\(<refresh_rate_config[^>]*version="\)[0-9]*"#\120990101"#' "$BASE" | grep -v 'support144Hz' > "$T.1" || return 1
  # 7.6.1（修 ColorOS 17 上 >120Hz 亮度调节失效）：**不再写 highBrightnessRateId**。
  #   系统份根本没有这个属性，我们原来强行注入 highBrightnessRateId="4"（=144Hz），等于告诉框架
  #   "高亮度时强制用 144Hz"，ColorOS 17 的亮度/刷新率联动会因此把亮度条废掉（表现为 144/150/165
  #   下调亮度无反应）。现在只保留系统份自己的值（没有就不写），行为回到官方默认。
  cp -f "$T.1" "$T.2"
  if grep -q 'disableViewOverrideDefault' "$T.2"; then sed -e 's#disableViewOverrideDefault="[a-z]*"#disableViewOverrideDefault="true"#' "$T.2" > "$T.3"; else sed -e 's#<config #<config disableViewOverrideDefault="true" #' "$T.2" > "$T.3"; fi
  if grep -q 'defaultMaxRate' "$T.3"; then sed -e 's#defaultMaxRate="[0-9]*"#defaultMaxRate="144"#' "$T.3" > "$T.3a"; else sed -e 's#<config #<config defaultMaxRate="144" #' "$T.3" > "$T.3a"; fi
  if grep -q 'extremeHighEnable' "$T.3a"; then sed -e 's#extremeHighEnable="[a-z]*"#extremeHighEnable="true"#' "$T.3a" > "$T.3b"; else sed -e 's#<config #<config extremeHighEnable="true" #' "$T.3a" > "$T.3b"; fi
  awk -v pkgs="$PKGS" '/<config /{print; n=split(pkgs,a," "); for(i=1;i<=n;i++) print "  <support144Hz package=\"" a[i] "\" />"; next} {print}' "$T.3b" > "$T.4"
  NEWV=$(grep -o '<refresh_rate_config[^>]*version="[0-9]*"' "$T.4" | head -1 | grep -o '[0-9]*"$' | tr -cd '0-9')
  CFG=$(grep -o '<config [^>]*>' "$T.4" | head -1)
  BAD=0
  for a in defaultMaxRate extremeHighEnable disableViewOverrideDefault; do
    c=$(echo "$CFG" | grep -o "$a=" | wc -l | tr -cd '0-9')
    [ "$c" != "1" ] && { BAD=1; log "apply: 属性重复 $a=$c"; }
  done
  if [ ! -s "$T.4" ] || [ "$NEWV" != "20990101" ] || [ "$BAD" = "1" ]; then
    log "apply: 生成/校验未通过 (version=$NEWV bad=$BAD) -> 不写入"
    echo "生成/校验未通过 —— 本次【不写入】（原文件未动）"
    rm -f "$T.1" "$T.2" "$T.3" "$T.3a" "$T.3b" "$T.4"
    return 1
  fi
  cp -f "$T.4" "$DST" || { rm -f "$T.1" "$T.2" "$T.3" "$T.3a" "$T.3b" "$T.4"; return 1; }
  chmod 644 "$DST" 2>/dev/null; chown 1000:1000 "$DST" 2>/dev/null
  rm -f "$T.1" "$T.2" "$T.3" "$T.3a" "$T.3b" "$T.4"
  date '+%Y-%m-%d %H:%M:%S' > "$MARK" 2>/dev/null
  rm -f "$NDONE" 2>/dev/null
  log "applied: version=20990101 base=$BASE -> $DST"
  R0=$(cat "$STATE/last.applied.rate" 2>/dev/null | tr -cd '0-9')
  case "$R0" in 1|2|3|4) do_tier "$R0" >/dev/null 2>&1 ;; esac
  echo "已写入 $DST（重启后框架按新配置加载）"
  return 0
}

do_pin() {
  R="$1"
  case "$R" in 1|2|3|4) ;; *)
    R=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null | tr -cd '0-9')
    case "$R" in 1|2|3|4) ;; *) R=4 ;; esac ;;
  esac
  patched || { echo "还没打补丁（先 apply）；本次不动"; return 1; }
  [ -f "$PINLIST" ] || { echo "缺少 pin_list.txt，本次不动"; return 1; }
  WANT=$(build_pinlist)
  [ "$WANT" -lt 1 ] && { echo "生效名单为空，本次不动"; return 1; }
  EX=$(pin_regex)
  [ -z "$EX" ] && { echo "生效名单里没有有效包名，本次不动"; return 1; }
  log "pinlist: 生效名单 $WANT 个包（我们自己的 + 厂商 disableViewOverride 包）"
  T=$STATE/pin.tmp
  NB=$(grep -c '<item ' "$DST" | tr -cd '0-9')
  # 只删【我们自己】上次插入的条目：必须是名单里的包、不带 activity=、且两个属性都对上；
  # 厂商原有条目（含 activity 级条目）一行都不动。
  awk -v ex="$EX" '{
    if ($0 ~ ("package=\"" ex "\"") && $0 !~ /activity=/ && $0 ~ /disableViewOverride="true"/ && $0 ~ /enableWinOverride="false"/) next;
    print
  }' "$DST" > "$T.1" || return 1
  NA=$(grep -c '<item ' "$T.1" | tr -cd '0-9')
  log "pin: 清理旧钉档 $NB -> $NA 条"
  # 插到文件末尾（同 tag 后出现者覆盖厂商的包级条目；activity 级条目不受影响）
  awk -v rate="$R" -v list="$PINLIST" '
    /<\/refresh_rate_config>/ {
      while ((getline line < list) > 0) {
        gsub(/\r/, "", line); gsub(/[[:space:]]/, "", line);
        if (line == "" || substr(line,1,1) == "#") continue;
        print "  <item package=\"" line "\" rateId=\"" rate "-" rate "-" rate "-" rate "\" disableViewOverride=\"true\" enableWinOverride=\"false\" />";
      }
      close(list);
    }
    { print }
  ' "$T.1" > "$T.2"
  NPIN=$(grep -c "rateId=\"$R-$R-$R-$R\" disableViewOverride=\"true\" enableWinOverride=\"false\"" "$T.2" | tr -cd '0-9')
  NEWV=$(grep -o '<refresh_rate_config[^>]*version="[0-9]*"' "$T.2" | head -1 | grep -o '[0-9]*"$' | tr -cd '0-9')
  NITEM=$(grep -c '<item ' "$T.2" | tr -cd '0-9')
  ADDED=$((NITEM - NA))
  if [ ! -s "$T.2" ] || [ "$NEWV" != "20990101" ] || [ "$NPIN" != "$WANT" ] || [ "$ADDED" != "$WANT" ]; then
    log "pin: 校验未通过 newv=$NEWV npin=$NPIN/$WANT added=$ADDED/$WANT -> 不写入"
    echo "钉档生成/校验未通过（$NPIN/$WANT）—— 本次【不写入】"
    rm -f "$T.1" "$T.2"
    return 1
  fi
  cp -f "$T.2" "$DST" || { rm -f "$T.1" "$T.2"; return 1; }
  chmod 644 "$DST" 2>/dev/null; chown 1000:1000 "$DST" 2>/dev/null
  rm -f "$T.1" "$T.2"
  echo "$R" > "$PINRATE" 2>/dev/null
  cksum "$EFFPIN" 2>/dev/null | awk '{print $1"-"$2}' > "$STATE/pin.sig" 2>/dev/null
  log "pin: rate=$R apps=$NPIN -> $DST"
  do_tier "$R" >/dev/null 2>&1
  echo "已钉住 $NPIN 个应用为第 $R 档（4=144 / 3=120 / 1=90 / 2=60），重启后生效"
  return 0
}

pinsig() {
  build_pinlist >/dev/null 2>&1
  cksum "$EFFPIN" 2>/dev/null | awk '{print $1"-"$2}'
}

pinlist() {
  N=$(build_pinlist)
  echo "生效名单 $N 个包（$EFFPIN）"
  echo "  我们自己维护的：$(grep -vc '^[[:space:]]*#\|^[[:space:]]*$' "$PINLIST" 2>/dev/null)"
  echo "  厂商 disableViewOverride 包：$(sed -n 's/.*<item[^>]*package="\([^"]*\)"[^>]*disableViewOverride="true".*/\1/p' "$SYS" 2>/dev/null | sort -u | grep -c .)"
  echo "  三角洲行动: $(grep -c 'com.tencent.tmgp.dfm' "$EFFPIN" 2>/dev/null) 条"
  head -5 "$EFFPIN" 2>/dev/null | sed 's/^/    /'
}

do_pin_off() {
  [ -f "$DST" ] || { echo "数据份不存在，无需处理"; return 0; }
  build_pinlist >/dev/null 2>&1
  EX=$(pin_regex)
  [ -z "$EX" ] && { echo "生效名单为空，无需处理"; return 0; }
  T=$STATE/pin.tmp
  NB=$(grep -c '<item ' "$DST" | tr -cd '0-9')
  awk -v ex="$EX" '{
    if ($0 ~ ("package=\"" ex "\"") && $0 !~ /activity=/ && $0 ~ /disableViewOverride="true"/ && $0 ~ /enableWinOverride="false"/) next;
    print
  }' "$DST" > "$T.1" || return 1
  NA=$(grep -c '<item ' "$T.1" | tr -cd '0-9')
  NEWV=$(grep -o '<refresh_rate_config[^>]*version="[0-9]*"' "$T.1" | head -1 | grep -o '[0-9]*"$' | tr -cd '0-9')
  log "pin-off: item $NB -> $NA（只删自己的条目）"
  if [ ! -s "$T.1" ] || [ "$NEWV" != "20990101" ]; then echo "校验未通过 —— 不写入"; rm -f "$T.1"; return 1; fi
  cp -f "$T.1" "$DST" && chmod 644 "$DST" 2>/dev/null && chown 1000:1000 "$DST" 2>/dev/null
  rm -f "$T.1" "$PINRATE"
  log "pin-off: 已撤掉钉档条目"
  echo "已撤掉钉档条目（重启后生效）"
  return 0
}

# 让框架自己的“默认档位”跟着用户档位走，并让框架热加载配置。
# 依据（反编译）：Configs.getDefaultRateId(pickMode) 取的是 defaultRateId="a-b-c-d" 里的第 pickMode 位，
#   pickMode>=4 时取最后一位；我们的 144 档（设置值 4）恰好落到最后一位。
#   厂商原值是 1-1-2-3 —— 最后一位是 3(120Hz)，所以框架在 144 档下的“自己的默认档”是 120，
#   这就是它反复把 144 拉回 120/60 的原因。把最后一位改成当前档位即可让框架与模块一致。
do_tier() {
  R="$1"
  case "$R" in 1|2|3|4) ;; *)
    R=$(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null | tr -cd '0-9')
    case "$R" in 1|2|3|4) ;; *) R=4 ;; esac ;;
  esac
  patched || return 0
  OLD=$(grep -o 'defaultRateId="[0-9]-[0-9]-[0-9]-[0-9]"' "$DST" | head -1)
  [ -z "$OLD" ] && { log "tier: 配置里没有 defaultRateId，跳过"; return 1; }
  NEW=$(echo "$OLD" | sed -e "s#-[0-9]\"\$#-$R\"#")
  if [ "$OLD" != "$NEW" ]; then
    T=$STATE/tier.tmp
    sed -e "s#$OLD#$NEW#" "$DST" > "$T.1" || return 1
    V=$(grep -o '<refresh_rate_config[^>]*version="[0-9]*"' "$T.1" | head -1 | grep -o '[0-9]*"$' | tr -cd '0-9')
    if [ -s "$T.1" ] && [ "$V" = "20990101" ]; then
      cp -f "$T.1" "$DST" && chmod 644 "$DST" 2>/dev/null && chown 1000:1000 "$DST" 2>/dev/null
      log "tier: $OLD -> $NEW"
      echo "框架默认档位: $OLD -> $NEW"
    else
      rm -f "$T.1"; log "tier: 校验未通过，不写入"; return 1
    fi
    rm -f "$T.1"
  else
    echo "框架默认档位已是 $NEW"
  fi
  do_reload
}

# 让框架立刻重读配置文件（不用重启）。
# 依据：RefreshRateConfigUpdater 注册在 RomUpdateObserver 的 FILTER_NAME="sys_refresh_rate_config" 上，
#   收到 oplus.intent.action.ROM_UPDATE_CONFIG_SUCCESS + StringArrayList 附加项 ROM_UPDATE_CONFIG_LIST 时重读配置。
do_reload() {
  am broadcast -a oplus.intent.action.ROM_UPDATE_CONFIG_SUCCESS \
     --esa ROM_UPDATE_CONFIG_LIST sys_refresh_rate_config >/dev/null 2>&1
  log "reload: 已广播 ROM_UPDATE_CONFIG_SUCCESS(sys_refresh_rate_config)"
  echo "已广播让框架重读配置（立刻生效，不需要重启）"
  return 0
}

# ===== 7.4.14：VRR / 触摸空闲降频补丁 =====
# 依据（他那版 oplus-services.jar 与 /my_product/etc/oplus_vrr_config.json）：
#   com.oplus.vrr 的 TouchIdle：默认 timeout=2500（2.5 秒）无触摸且画面无变化就降频；
#   配置是 JSON 数组：/my_product/etc/oplus_vrr_config.json（只读，version 20250827）
#                     /data/system/oplus_vrr_config.json（可写，框架选 version 更大的那份）
#   主键：touch_idle=true / timeout / blacklist（进名单的应用不降频，游戏都在里面，MT管理器不在 -> 一停手就掉）
# 本补丁：把数据侧写成 touch_idle=false + version=20990101，并广播 oplus_adfr_config 让框架重读。
VJSON_SYS=/my_product/etc/oplus_vrr_config.json
VJSON_DST=/data/system/oplus_vrr_config.json
VJSON_BAK=/data/system/oplus_vrr_config.json.dshbak

vrr_state() {
  if [ -f "$VJSON_DST" ] && grep -q '20990101' "$VJSON_DST" 2>/dev/null && grep -q '"touch_idle": *false' "$VJSON_DST" 2>/dev/null; then
    if grep -q '"touch_frame_change": *false' "$VJSON_DST" 2>/dev/null; then echo strong; else echo closed; fi
  elif [ -f "$VJSON_DST" ]; then
    echo other
  else
    echo default
  fi
}

do_vrr_reload() {
  am broadcast -a oplus.intent.action.ROM_UPDATE_CONFIG_SUCCESS --esa ROM_UPDATE_CONFIG_LIST oplus_adfr_config >/dev/null 2>&1
  log "vrr: 已广播 ROM_UPDATE_CONFIG_SUCCESS(oplus_adfr_config)"
  return 0
}

do_vrr_apply() {
  LV="$1"
  [ -f "$MODDIR/novrr" ] && { log "vrr: novrr 标记存在 -> 跳过"; echo "VRR 补丁已关闭（novrr）"; return 0; }
  [ -f "$VJSON_SYS" ] || { log "vrr: 找不到 $VJSON_SYS"; echo "找不到系统侧 VRR 配置，跳过"; return 1; }
  if [ "$(vrr_state)" = "closed" ]; then echo "触摸空闲降频已是关闭状态"; return 0; fi
  if [ ! -f "$STATE/vrr.saved" ]; then
    if [ -f "$VJSON_DST" ]; then cp -f "$VJSON_DST" "$VJSON_BAK" 2>/dev/null; echo "data_existed=1" > "$STATE/vrr.saved";
    else echo "data_existed=0" > "$STATE/vrr.saved"; fi
  fi
  BASE="$VJSON_SYS"
  if [ -f "$VJSON_DST" ]; then
    dv=$(grep -o '"version": *[0-9][0-9]*' "$VJSON_DST" 2>/dev/null | head -1 | tr -cd '0-9')
    sv=$(grep -o '"version": *[0-9][0-9]*' "$VJSON_SYS" 2>/dev/null | head -1 | tr -cd '0-9')
    if [ -n "$dv" ] && [ -n "$sv" ] && [ "$dv" -ge "$sv" ]; then BASE="$VJSON_DST"; fi
  fi
  V=$STATE/vrr.tmp
  sed -e 's/"version": *[0-9][0-9]*/"version": 20990101/' -e 's/"touch_idle": *true/"touch_idle": false/' "$BASE" > "$V.1" || return 1
  # 7.5.3 vrr-strong：把其余几个"会自己改帧率"的开关一起关掉（可选，strong 才做）
  #   依据：com.oplus.vrr.OPlusOnlineConfigManager 读 touch_frame_change / limit_fps_when_app_exit，
  #   OPlusVRRUtils 定义 DIRECTOR_NAME=refreshrate_director / RECORD_NAME=record_reduce_rate_config
  if [ "$LV" = "strong" ]; then
    sed -e 's/"touch_frame_change": *true/"touch_frame_change": false/' \
        -e 's/"limit_fps_when_app_exit": *true/"limit_fps_when_app_exit": false/' \
        -e 's/"refreshrate_director": *true/"refreshrate_director": false/' "$V.1" > "$V.1s" 2>/dev/null || { rm -f "$V.1" "$V.1s"; return 1; }
    # record_reduce_rate_config 是跨行对象（录屏/投屏时会强制降到 2/3 档）-> 用 awk 整块换成空对象
    awk '/"record_reduce_rate_config"/ { inblk=1; c=1; print "        \"record_reduce_rate_config\": {}"; next }
         inblk == 1 { c += gsub(/{/, "{"); c -= gsub(/}/, "}"); if (c <= 0) inblk=0; next }
         { print }' "$V.1s" > "$V.1t" 2>/dev/null || { rm -f "$V.1" "$V.1s" "$V.1t"; return 1; }
    mv -f "$V.1t" "$V.1s" 2>/dev/null
    ob=$(grep -o '{' "$V.1s" 2>/dev/null | wc -l); cb=$(grep -o '}' "$V.1s" 2>/dev/null | wc -l)
    ob0=$(grep -o '{' "$BASE" 2>/dev/null | wc -l); cb0=$(grep -o '}' "$BASE" 2>/dev/null | wc -l)
    ks=$(grep -c -E '"(filter_name|touch_idle|adfr_enable|refreshrate_director|touch_frame_change|record_reduce_rate_config|limit_fps_when_app_exit|big_data|mvt|cvt)"' "$V.1s" 2>/dev/null)
    if ! grep -q '"touch_frame_change": false' "$V.1s" \
       || ! grep -q '"limit_fps_when_app_exit": false' "$V.1s" \
       || ! grep -q '"refreshrate_director": false' "$V.1s" \
       || ! grep -q '"record_reduce_rate_config": {}' "$V.1s" \
       || [ "$ob" != "$cb" ] || [ "$ob" != "$ob0" ] || [ "$cb" != "$cb0" ] || [ "$ks" -lt 8 ]; then
      echo "vrr-strong 生成/校验未通过（括号 $ob/$cb 原 $ob0/$cb0 关键块 $ks）-> 本次【不写入】"
      log "vrr strong: 校验失败 ob=$ob cb=$cb ob0=$ob0 cb0=$cb0 keys=$ks"
      rm -f "$V.1" "$V.1s"; return 1
    fi
    mv -f "$V.1s" "$V.1"
  fi
  if [ ! -s "$V.1" ] || ! grep -q '"version": 20990101' "$V.1" || ! grep -q '"touch_idle": false' "$V.1"; then
    log "vrr: 生成/校验未通过 -> 不写入"
    echo "VRR 补丁生成/校验未通过 —— 本次【不写入】（原文件未动）"
    rm -f "$V.1"; return 1
  fi
  cp -f "$V.1" "$VJSON_DST" || { rm -f "$V.1"; return 1; }
  chmod 644 "$VJSON_DST" 2>/dev/null; chown 1000:1000 "$VJSON_DST" 2>/dev/null
  rm -f "$V.1"
  date '+%Y-%m-%d %H:%M:%S' > "$STATE/vrr.done" 2>/dev/null
  log "vrr: touch_idle -> false, version -> 20990101 (base=$BASE, level=$LV)"
  do_vrr_reload
  if [ "$LV" = "strong" ]; then
    echo "已关闭【VRR 全套自动改帧率】：触摸空闲降频 + 触摸帧率切换 + 退出应用限帧 + 录屏/投屏降档"
  else
    echo "已关闭【触摸空闲降频】（数据侧 $VJSON_DST，重启后完全生效）"
  fi
  return 0
}

do_vrr_revert() {
  de=$(sed -n 's/^data_existed=//p' "$STATE/vrr.saved" 2>/dev/null)
  if [ -f "$VJSON_BAK" ]; then cp -f "$VJSON_BAK" "$VJSON_DST" 2>/dev/null && echo "已用备份还原 VRR 配置";
  elif [ "$de" = "0" ]; then rm -f "$VJSON_DST" 2>/dev/null && echo "原本没有数据侧 VRR 配置 -> 已删除";
  else rm -f "$VJSON_DST" 2>/dev/null && echo "没有备份 -> 已删除数据侧 VRR 配置（框架自动用回系统侧）"; fi
  chmod 644 "$VJSON_DST" 2>/dev/null; chown 1000:1000 "$VJSON_DST" 2>/dev/null
  rm -f "$VJSON_BAK" "$STATE/vrr.saved" "$STATE/vrr.done" 2>/dev/null
  do_vrr_reload
  log "vrr: reverted"
  return 0
}

do_revert() {
  data_existed=$(sed -n 's/^data_existed=//p' "$SAVED" 2>/dev/null)
  oldsw=$(sed -n 's/^extreme_high_switch=//p' "$SAVED" 2>/dev/null)
  if [ -f "$BAK" ]; then cp -f "$BAK" "$DST" 2>/dev/null && echo "已用备份还原: $DST"
  elif [ "$data_existed" = "0" ]; then rm -f "$DST" 2>/dev/null && echo "原始没有数据份 -> 已删除 $DST"
  else rm -f "$DST" 2>/dev/null && echo "没有备份记录 -> 已删除数据份"; fi
  chmod 644 "$DST" 2>/dev/null; chown 1000:1000 "$DST" 2>/dev/null
  if [ -n "$oldsw" ] && [ "$oldsw" != "null" ]; then settings put global app_extreme_high_refresh_switch "$oldsw" 2>/dev/null;
  elif [ "$oldsw" = "null" ]; then settings delete global app_extreme_high_refresh_switch 2>/dev/null; fi
  rm -f "$BAK" "$MARK" "$SAVED" "$NDONE" "$PINRATE" 2>/dev/null
  do_vrr_revert >/dev/null 2>&1
  log "reverted（配置已还原）"
  echo "已还原，重启后框架按原来那份配置加载"
  return 0
}

do_post() {
  patched || return 0
  [ -f "$NDONE" ] && return 0
  settings get global app_extreme_high_refresh_switch >/dev/null 2>&1 || return 0
  old=$(settings get global app_extreme_high_refresh_switch 2>/dev/null)
  grep -q '^extreme_high_switch=' "$SAVED" 2>/dev/null || echo "extreme_high_switch=$old" >> "$SAVED"
  settings put global app_extreme_high_refresh_switch 1 2>/dev/null
  date '+%Y-%m-%d %H:%M:%S' > "$NDONE" 2>/dev/null
  log "settings: app_extreme_high_refresh_switch $old -> 1"
  return 0
}

do_status() {
  # 7.5.15：先把生效名单算出来，打印的条数才是真实要钉的数量
  build_pinlist >/dev/null 2>&1
  if patched; then P="已生效"; else P="未生效"; fi
  if [ -f "$MODDIR/novendor" ]; then A="关（novendor）"; else A="开"; fi
  PR=$(cat "$PINRATE" 2>/dev/null | tr -cd '0-9')
  if [ -n "$PR" ]; then PP="已钉住 第 $PR 档（$(pin_count) 个应用）"; else PP="未钉住"; fi
  echo "vendor144 补丁: $P   自动打补丁: $A   钉档: $PP"
  echo "数据份: $([ -f "$DST" ] && echo 存在 || echo 不存在)  备份: $([ -f "$BAK" ] && echo 有 || echo 无)"
  grep -o '<config [^>]*>' "$DST" 2>/dev/null | head -1 | cut -c1-240
  echo "support144Hz: $(grep -c support144Hz "$DST" 2>/dev/null)   item 总数: $(grep -c '<item ' "$DST" 2>/dev/null)   框架默认档 $(grep -o 'defaultRateId=\"[0-9-]*\"' "$DST" 2>/dev/null | head -1)"
  echo "内核模块 verified: $(grep -o 'verified=[01]' "$MK/status" 2>/dev/null | head -1)   档位: $(settings get secure oplus_customize_screen_refresh_rate 2>/dev/null)"
  echo "VRR(触摸空闲降频等): $(vrr_state)（default=厂商默认 / closed=只关了 touch_idle / strong=全套自动改帧率都关了 / other=被别的配置覆盖）"
  echo "app_extreme_high_refresh_switch = $(settings get global app_extreme_high_refresh_switch 2>/dev/null)"
  echo "渲染上限: $(dumpsys display 2>/dev/null | grep -o 'renderFrameRate [0-9.]*' | head -1)"
}

case "$1" in
  auto)
    [ -f "$MODDIR/novendor" ] && { log "auto: novendor 标记存在 -> 跳过"; exit 0; }
    patched || do_apply >/dev/null 2>&1
    if [ -f "$MODDIR/pin" ]; then
      R=$(cat "$PINRATE" 2>/dev/null | tr -cd '0-9')
      [ -z "$R" ] && R=4
      do_pin "$R" >/dev/null 2>&1
    fi
    do_vrr_apply >/dev/null 2>&1
    exit 0
    ;;
  apply) do_apply ;;
pinsig) pinsig ;;
pinlist) pinlist ;;
  pin) shift; do_pin "$1" ;;
  tier) shift; do_tier "$1" ;;
  vrr) do_vrr_apply ;;
  vrr-strong) do_vrr_apply strong ;;
  vrr-state) vrr_state ;;
  vrr-revert) do_vrr_revert ;;
  vrr-reload) do_vrr_reload ;;
  reload) do_reload ;;
  pin-off) do_pin_off ;;
  revert) do_revert ;;
  settings|post) do_post ;;
  status|*) do_status ;;
esac
