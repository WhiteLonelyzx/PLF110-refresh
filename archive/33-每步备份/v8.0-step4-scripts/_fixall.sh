#!/system/bin/sh
S=/data/adb/plf110_refresh
P=/sys/module/plf110_144_mode/parameters
rm -f $S/hi.test
echo 0 > $S/hi.pref
echo 0 > $P/hi_enable
touch /data/adb/modules/plf110_refresh/nothread
settings put secure plf110_caps_145 1
settings put secure plf110_high_trusted 145
settings put secure plf110_high_trial_until 0
settings put secure plf110_high_state ok
settings put secure plf110_tier_intent 4
settings put secure plf110_high_rate 144
settings put secure oplus_customize_screen_refresh_rate 4
echo "hi.pref=$(cat $S/hi.pref) hi_enable=$(cat $P/hi_enable) nothread=$(getprop sys.oplus.display.refreshrate.thread) high=$(settings get secure plf110_high_rate)"
