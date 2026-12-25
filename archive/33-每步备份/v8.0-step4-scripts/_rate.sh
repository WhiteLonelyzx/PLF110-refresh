#!/system/bin/sh
# _rate.sh [秒] : 帧中断计数器 + /proc/uptime，长时间平均算面板真实刷新率
P=/sys/module/plf110_144_mode/parameters
N="${1:-10}"
F1=$(grep -o "frames=[0-9]*" $P/diag | head -1 | cut -d= -f2)
U1=$(cut -d" " -f1 /proc/uptime)
sleep $N
F2=$(grep -o "frames=[0-9]*" $P/diag | head -1 | cut -d= -f2)
U2=$(cut -d" " -f1 /proc/uptime)
DF=$((F2-F1))
echo "frames +$DF over $(awk -v a="$U1" -v b="$U2" 'BEGIN{printf "%.2f", b-a}')s"
awk -v f="$DF" -v a="$U1" -v b="$U2" 'BEGIN{d=b-a; if(d<=0){print "DT<=0"; exit} printf "MEASURED = %.2f Hz\n", f/d}'
echo "kern: $(grep -o 'active_fps=[0-9-]*' $P/status | head -1) $(grep -o 'link=[0-9]*' $P/status | head -1) $(grep -o 'hopping=[0-9]*' $P/status | head -1) vfp144=$(cat $P/vfp144) hivfp=$(cat $P/hi_vfp 2>/dev/null) target=$(cat $P/hi_target 2>/dev/null)"
