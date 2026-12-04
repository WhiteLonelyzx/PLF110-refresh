#!/system/bin/sh
echo '===== init 服务里的 composer ====='
getprop | grep -iE 'composer|hwc' | head -n 20
echo '===== 进程 ====='
ps -A 2>/dev/null | grep -iE 'composer|hwc' | head -n 10
echo '===== bootanim / boot ====='
getprop sys.boot_completed
getprop service.bootanim.exit
