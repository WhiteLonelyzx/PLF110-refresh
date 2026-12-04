#!/system/bin/sh
# _sel.sh <fps>  按帧率选模式（只做选择与核对，不改开关）
T="$1"
P=/sys/module/plf110_144_mode/parameters
BLK=$(dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}')
MID=$(printf "%s\n" "$BLK" | grep -E '^ +[{]id=[0-9]+,' | grep "vsyncRate=$T.0" | head -1 | sed -n 's/.*{id=\([0-9][0-9]*\),.*/\1/p')
echo "target=$T Hz  mode_id=${MID:-NONE}"
[ -n "$MID" ] || { echo "框架表里找不到该档"; exit 1; }
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 "$MID" >/dev/null 2>&1
sleep 2
echo "active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1 | cut -d= -f2)  link=$(grep -o 'link=[0-9]*' $P/status | head -1 | cut -d= -f2)  hop=$(grep -o 'hopping=[0-9]*' $P/status | head -1 | cut -d= -f2)"
echo "effective=$(grep -o 'effective refresh ~[0-9]*' $P/diag | head -1)"
