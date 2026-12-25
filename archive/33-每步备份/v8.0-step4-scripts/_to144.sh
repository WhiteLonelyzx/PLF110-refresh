#!/system/bin/sh
settings put secure plf110_high_rate 144
settings put secure plf110_tier_intent 4
echo "rate=$(settings get secure plf110_high_rate)"
