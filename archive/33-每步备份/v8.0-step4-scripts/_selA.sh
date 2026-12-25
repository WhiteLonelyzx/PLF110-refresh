#!/system/bin/sh
# 方案 A 选择器：_selA.sh <144|150|158|160|165>
#   hi_target 重定时那条索引 1 的模式 -> 清 id0 -> 设 id1 -> 核对
T="$1"
P=/sys/module/plf110_144_mode/parameters
echo "$T" > $P/hi_target 2>/dev/null || { echo "没有 hi_target 参数（ko 不对）"; exit 1; }
sleep 1
service call SurfaceFlinger 1035 i32 0 >/dev/null 2>&1
sleep 1
service call SurfaceFlinger 1035 i32 1 >/dev/null 2>&1
sleep 3
AF=$(grep -o "active_fps=[0-9-]*" $P/status | head -1 | cut -d= -f2)
LK=$(grep -o "link=[0-9]*" $P/status | head -1 | cut -d= -f2)
HP=$(grep -o "hopping=[0-9]*" $P/status | head -1 | cut -d= -f2)
EF=$(grep -o "effective refresh ~[0-9]*" $P/diag | head -1)
echo "target=$T  active_fps=$AF  link=$LK  hop=$HP  $EF"
[ "$AF" = "$T" ] || { echo "没切上去"; exit 1; }
