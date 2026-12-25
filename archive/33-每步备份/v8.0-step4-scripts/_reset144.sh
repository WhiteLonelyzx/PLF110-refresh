#!/system/bin/sh
settings put secure plf110_high_rate 144
settings put secure oplus_customize_screen_refresh_rate 4
settings put secure plf110_high_state ok
rm -f /data/adb/plf110_refresh/loop.pid
echo "reset: high=$(settings get secure plf110_high_rate) tier=$(settings get secure oplus_customize_screen_refresh_rate)"
