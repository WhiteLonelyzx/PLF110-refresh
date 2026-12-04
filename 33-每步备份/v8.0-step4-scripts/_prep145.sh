#!/system/bin/sh
S=/data/adb/plf110_refresh
rm -f $S/hi.test
echo 1 > $S/hi.pref
settings put secure plf110_caps_145 1
settings put secure plf110_high_trusted 145
settings put secure plf110_high_trial_until 0
settings put secure plf110_high_state ok
settings put secure plf110_tier_intent 4
settings put secure plf110_high_rate 144
settings put secure oplus_customize_screen_refresh_rate 4
echo "prep done: high=$(settings get secure plf110_high_rate) trusted=$(settings get secure plf110_high_trusted)"
