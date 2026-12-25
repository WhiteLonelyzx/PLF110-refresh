#!/system/bin/sh
setprop sys.oplus.display.refreshrate.support_144hz_for_special_package 1
settings put secure extreme_high_enable 1
settings put secure oplus_customize_screen_refresh_rate 0
settings put system peak_refresh_rate 144.0
settings put system min_refresh_rate 144.0
echo 1 > /sys/module/plf110_144_mode/parameters/retime
sleep 1
cmd display set-user-preferred-display-mode 1080 2392 144
sleep 1
service call SurfaceFlinger 1035 i32 1
sleep 2
echo "--- module params ---"
for p in installed verified param_fixes data_rate active_fps retime; do
  printf "%s=" "$p"
  cat /sys/module/plf110_144_mode/parameters/$p 2>/dev/null
  echo
done
echo "--- mode ---"
dumpsys SurfaceFlinger | grep -m1 activeMode
echo "--- ratemount ---"
mount | grep -c refresh_rate_config
