#!/system/bin/sh
M=/data/adb/modules/plf110_refresh
S=/data/adb/plf110_refresh
echo "== ko 目录 =="
ls -la $M/ko 2>&1 | head -n 6
echo "== 实际 ko 文件 =="
find $M/ko -name "*.ko" 2>/dev/null
echo "== 参数 =="
P=/sys/module/plf110_144_mode/parameters
echo "hi_enable=$(cat $P/hi_enable 2>/dev/null)"
echo "status: $(cat $P/status 2>/dev/null)"
echo "== 设置 =="
echo "tier=$(settings get secure oplus_customize_screen_refresh_rate) high=$(settings get secure plf110_high_rate) caps=$(settings get secure plf110_caps_145) feat=$(settings get secure plf110_feat) mvc=$(settings get secure plf110_module_vc) mv=$(settings get secure plf110_module_v)"
echo "== 框架 =="
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
echo "== 面板 =="
cat /proc/mtkfb 2>/dev/null | grep -i -m2 fps
echo "== autoload 尾 =="
tail -n 12 $S/autoload.log 2>/dev/null
