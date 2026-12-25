#!/system/bin/sh
echo '===== dumpsys SurfaceFlinger --displays ====='
dumpsys SurfaceFlinger --displays 2>/dev/null | head -n 25
echo '===== grep config/mode in dumpsys SurfaceFlinger ====='
dumpsys SurfaceFlinger 2>/dev/null | grep -iE 'config|displaymode|activeMode' | head -n 15
