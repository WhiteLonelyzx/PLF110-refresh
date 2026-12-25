#!/system/bin/sh
P=/sys/module/plf110_144_mode/parameters
S=/data/adb/plf110_refresh
cnt() {
  dumpsys SurfaceFlinger --displays 2>/dev/null | awk '/^Display /{n++} n>=2{exit} {print}' | grep -cE '^ +\{id=[0-9]+,'
}
echo "### 初始: hi_enable=$(cat $P/hi_enable) avail=$(grep -o 'avail=[0-9]*' $P/status | head -1 | cut -d= -f2) SF=$(cnt) 模式"
echo '### echo 1 -> 应自动重载 HWC'
echo 1 > $P/hi_enable
sleep 10
echo "  after: avail=$(grep -o 'avail=[0-9]*' $P/status | head -1 | cut -d= -f2) SF=$(cnt) 模式  active_fps=$(grep -o 'active_fps=[0-9-]*' $P/status | head -1 | cut -d= -f2)"
echo '### sync.log 最近 3 条 hwc/重载相关'
grep -i 'hwc' $S/sync.log 2>/dev/null | tail -n 3
