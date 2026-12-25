#!/system/bin/sh
# vendor144.sh v5 —— 让厂商框架自己认 144（含“高亮度模式”也走 144），不改分区、可随时还原
# 原理：框架在两份 refresh_rate_config.xml 里选 version 大的那份加载：
#     /my_product/etc/refresh_rate_config.xml   （系统份，只读）
#     /data/system/refresh_rate_config.xml      （数据份，可写；厂商 OTA 也会更新它）
# v4 补丁四件事：
#   ① defaultMaxRate=144            厂商默认上限抬到 144
#   ② extremeHighEnable=true        打开“极高高刷”通路
#   ③ highBrightnessRateId=4        高亮度模式下也按 144 档投票
#   ④ disableViewOverrideDefault=true ★忽略“应用窗口的刷新率偏好”（这条治“前台应用把档位抢回 120”）
#   ⑤ support144Hz 名单              允许 144 的应用清单
# 安全设计：① verified=0 时不做任何改动；② 只替换根元素 version 并立即校验，不通过就不写入；
#           ③ 先备份原数据份；④ 解析失败时框架自动退回系统份（已核对框架源码）。
SYS=""
for c in /my_product/etc/refresh_rate_config.xml /system_ext/etc/refresh_rate_config.xml /product/etc/refresh_rate_config.xml /odm/etc/refresh_rate_config.xml /vendor/etc/refresh_rate_config.xml; do
  [ -f "$c" ] && SYS="$c" && break
done
DST=/data/system/refresh_rate_config.xml
BAK=/data/system/refresh_rate_config.xml.dshbak
ST=/sys/module/plf110_144_mode/parameters/status
PKGS="com.oplus.launcher com.android.systemui com.android.settings com.android.launcher com.tencent.mm com.tencent.mobileqq com.ss.android.ugc.aweme com.sina.weibo com.xingin.xhs com.zhihu.android com.bilibili.app.in com.taobao.taobao com.jingdong.app.mall com.autonavi.minimap com.baidu.BaiduMap com.tencent.tmgp.sgame com.tencent.tmgp.pubgmhd com.netease.cloudmusic"

echo "=== 0) 安全预检 ==="
VID=$(grep -o 'verified=[01]' "$ST" 2>/dev/null | head -1 | cut -d= -f2)
[ -z "$VID" ] && VID="读不到"
echo "内核模块面板校验 verified = $VID"
if [ "$VID" = "0" ]; then
  echo "面板结构未通过校验（verified=0）—— 为安全起见本次【不做任何改动】。"
  exit 1
fi

echo ""
echo "=== 1) 环境 ==="
echo "系统份: $SYS"
if [ -f "$DST" ]; then echo "数据份: $DST  (已存在)"; else echo "数据份: $DST  (不存在)"; fi
if [ -z "$SYS" ]; then echo "找不到系统份配置，先停下"; exit 1; fi

vsys=$(grep -o 'version="[0-9]*"' "$SYS" 2>/dev/null | head -1 | tr -cd '0-9')
vdat=$(grep -o 'version="[0-9]*"' "$DST" 2>/dev/null | head -1 | tr -cd '0-9')
[ -z "$vsys" ] && vsys="无"
[ -z "$vdat" ] && vdat="无"
echo ""
echo "=== 2) 改之前 ==="
echo "系统份 version = $vsys   数据份 version = $vdat"
grep -o '<config [^>]*>' "$SYS" | head -1 | cut -c1-240
echo "系统份 support144Hz 条数: $(grep -c support144Hz "$SYS")"

if [ -f "$DST" ]; then cp -f "$DST" "$BAK" && echo "已备份原数据份 -> $BAK"; fi
BASE="$SYS"
if [ "$vdat" != "无" ] && [ "$vsys" != "无" ] && [ "$vdat" -gt "$vsys" ]; then BASE="$DST"; fi
echo "补丁基础 = $BASE"

echo ""
echo "=== 3) 生成补丁 ==="
sed -e 's#\(<refresh_rate_config[^>]*version="\)[0-9]*"#\120990101"#' "$BASE" > /data/local/tmp/_v1
if grep -q 'highBrightnessRateId' /data/local/tmp/_v1; then
  sed -e 's#highBrightnessRateId="[0-9]*"#highBrightnessRateId="4"#' /data/local/tmp/_v1 > /data/local/tmp/_v2
  echo "(高亮度属性已存在 -> 改为 4)"
else
  sed -e 's#<config #<config highBrightnessRateId="4" #' /data/local/tmp/_v1 > /data/local/tmp/_v2
  echo "(新增高亮度属性 = 4)"
fi
if grep -q 'disableViewOverrideDefault' /data/local/tmp/_v2; then
  sed -e 's#disableViewOverrideDefault="[a-z]*"#disableViewOverrideDefault="true"#' /data/local/tmp/_v2 > /data/local/tmp/_v2a
  echo '(应用窗口覆盖开关已存在 -> 改为 true)'
else
  sed -e 's#<config #<config disableViewOverrideDefault="true" #' /data/local/tmp/_v2 > /data/local/tmp/_v2a
  echo '(新增应用窗口覆盖开关 = true)'
fi
sed -e 's#<config #<config defaultMaxRate="144" extremeHighEnable="true" #' /data/local/tmp/_v2a > /data/local/tmp/_v2b
awk -v pkgs="$PKGS" '/<config /{print; n=split(pkgs,a," "); for(i=1;i<=n;i++) print "  <support144Hz package=\"" a[i] "\" />"; next} {print}' /data/local/tmp/_v2b > /data/local/tmp/_v3

NEWV=$(grep -o '<refresh_rate_config[^>]*version="[0-9]*"' /data/local/tmp/_v3 | head -1 | grep -o '[0-9]*"$' | tr -cd '0-9')
[ -z "$NEWV" ] && NEWV="无"
echo "生成文件根 version = $NEWV"
if [ ! -s /data/local/tmp/_v3 ] || [ "$NEWV" != "20990101" ]; then
  echo "生成/校验未通过 —— 本次【不写入】。"
  rm -f /data/local/tmp/_v1 /data/local/tmp/_v2 /data/local/tmp/_v2a /data/local/tmp/_v2b /data/local/tmp/_v3
  exit 1
fi
cp -f /data/local/tmp/_v3 "$DST"
chmod 644 "$DST" 2>/dev/null
chown 1000:1000 "$DST" 2>/dev/null
rm -f /data/local/tmp/_v1 /data/local/tmp/_v2 /data/local/tmp/_v2a /data/local/tmp/_v2b /data/local/tmp/_v3
settings put global app_extreme_high_refresh_switch 1 2>/dev/null

echo ""
echo "=== 4) 改之后 ==="
ls -l "$DST"
grep -o '<refresh_rate_config[^>]*version="[0-9]*"' "$DST" | head -1
grep -o '<config [^>]*>' "$DST" | head -1 | cut -c1-260
echo "support144Hz 条数: $(grep -c support144Hz "$DST")"
echo "global app_extreme_high_refresh_switch = $(settings get global app_extreme_high_refresh_switch)"
echo ""
echo "完成 → 请重启，然后按话术做监测并把结果发我。"
