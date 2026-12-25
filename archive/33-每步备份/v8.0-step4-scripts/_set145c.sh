#!/system/bin/sh
settings put secure plf110_high_rate 145
settings put secure plf110_high_trusted 145
settings put secure plf110_high_trial_until 0
settings put secure plf110_high_state ok
settings put secure plf110_tier_intent 4
echo "set: rate=$(settings get secure plf110_high_rate) trusted=$(settings get secure plf110_high_trusted) trial=$(settings get secure plf110_high_trial_until)"
