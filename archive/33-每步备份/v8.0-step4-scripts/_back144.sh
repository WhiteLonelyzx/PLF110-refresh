#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
settings put secure plf110_high_rate 144
echo "intent=$(settings get secure plf110_high_rate)"
sleep 12
echo "fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1)"
echo "mode165=$(cat $P/mode165)"
echo "vfp=$(cat $P/vfp144)"
tail -n 3 /data/adb/plf110_refresh/sync.log
