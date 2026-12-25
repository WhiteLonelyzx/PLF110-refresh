#!/system/bin/sh
echo "plf110_high_rate=$(settings get secure plf110_high_rate)"
echo "plf110_high_trusted=$(settings get secure plf110_high_trusted)"
echo "plf110_high_state=$(settings get secure plf110_high_state)"
echo "plf110_high_applied=$(settings get secure plf110_high_applied)"
echo "screen_refresh=$(settings get secure oplus_customize_screen_refresh_rate)"
P=/sys/module/plf110_144_mode/parameters
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1) mode165=$(cat $P/mode165)"
