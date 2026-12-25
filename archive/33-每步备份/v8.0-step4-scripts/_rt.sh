#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
st() { echo "  fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1) mode165=$(cat $P/mode165)"; }
echo "== 切 145 =="
settings put secure plf110_high_rate 145
sleep 14
st
echo "== 切回 144 =="
settings put secure plf110_high_rate 144
sleep 14
st
echo "== 再切 145 =="
settings put secure plf110_high_rate 145
sleep 14
st
echo "== 再切回 144 =="
settings put secure plf110_high_rate 144
sleep 14
st
