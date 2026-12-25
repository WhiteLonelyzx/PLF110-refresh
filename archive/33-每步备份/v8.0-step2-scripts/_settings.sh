#!/system/bin/sh
echo "oplus_customize_screen_refresh_rate = $(settings get secure oplus_customize_screen_refresh_rate)"
echo "peak_refresh_rate = $(settings get system peak_refresh_rate)"
echo "min_refresh_rate = $(settings get system min_refresh_rate)"
echo "plf110_high_rate = $(settings get secure plf110_high_rate)"
echo "plf110_high_trial_until = $(settings get secure plf110_high_trial_until)"
echo "plf110_high_applied = $(settings get secure plf110_high_applied)"
echo "extreme_high_enable = $(settings get secure extreme_high_enable)"
