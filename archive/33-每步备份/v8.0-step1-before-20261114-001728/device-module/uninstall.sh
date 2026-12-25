#!/system/bin/sh
# 模块被卸载（KernelSU/Magisk 里删除本模块）时自动执行：把模块做过的事还原
#   ① vendor144 补丁（/data/system/refresh_rate_config.xml）还原成原样
#   ② 调光联动关掉的“单脉冲调光”开关还原
MODDIR=${0%/*}
STATE=/data/adb/plf110_refresh
mkdir -p "$STATE" 2>/dev/null
log() { echo "$(date '+%m-%d %H:%M:%S') uninstall: $*" >> "$STATE/uninstall.log" 2>/dev/null; }

if [ -f "$MODDIR/vendor144.sh" ]; then
  sh "$MODDIR/vendor144.sh" vrr-revert >> "$STATE/uninstall.log" 2>&1
  sh "$MODDIR/vendor144.sh" revert >> "$STATE/uninstall.log" 2>&1
  log "vendor144 reverted"
fi

# 7.5.11（审计 A5）：动效限帧补丁、面板超频、设置页那几个键一起还原，别留尾巴
if [ -f "$MODDIR/dynframe.sh" ]; then
  sh "$MODDIR/dynframe.sh" revert >> "$STATE/uninstall.log" 2>&1
  log "dynframe reverted"
fi
if [ -w /sys/module/plf110_144_mode/parameters/mode165 ]; then
  echo 0 > /sys/module/plf110_144_mode/parameters/mode165 2>/dev/null
  log "mode165 reset to 144"
fi
settings put secure plf110_high_rate 144 2>/dev/null
settings put secure plf110_high_trial_until 0 2>/dev/null
settings delete secure plf110_high_trusted 2>/dev/null
settings delete secure plf110_high_applied 2>/dev/null
settings delete secure plf110_high_state 2>/dev/null
settings delete secure plf110_tier_intent 2>/dev/null
log "plf110_high_* keys cleared"

if [ -f "$STATE/single_pulse.saved" ]; then
  SV=$(cat "$STATE/single_pulse.saved" 2>/dev/null)
  if [ -n "$SV" ] && [ "$SV" != "null" ]; then
    settings put secure display_single_pulse_settings_switch "$SV" 2>/dev/null
    log "display_single_pulse_settings_switch restored to $SV"
  fi
  rm -f "$STATE/single_pulse.saved" 2>/dev/null
fi

echo "PLF110 刷新率四档：模块已卸载，vendor144 补丁与调光开关已还原（重启后生效）"
log "uninstall done"
exit 0
