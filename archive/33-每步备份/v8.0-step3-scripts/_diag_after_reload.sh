#!/system/bin/sh
S=/data/adb/plf110_refresh
M=/data/adb/modules/plf110_refresh
echo "tier=$(settings get secure oplus_customize_screen_refresh_rate) peak=$(settings get system peak_refresh_rate) min=$(settings get system min_refresh_rate)"
echo "pin.rate=$(cat $S/pin.rate 2>/dev/null) pin.sig=$(cat $S/pin.sig 2>/dev/null)"
echo "pin file exists: $([ -f $M/pin ] && echo yes || echo no)"
echo "--- displayManagerPolicy ---"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 displayManagerPolicy
echo "--- activeMode ---"
dumpsys SurfaceFlinger --displays 2>/dev/null | grep -m1 activeMode
echo "--- vendor config data ---"
ls -l /data/system/oplus_refresh_rate_config.json /data/system/oplus_vrr_config.json 2>/dev/null
echo "--- pin tool ---"
ls $M/pin_on.sh $M/vendor144.sh 2>/dev/null
