v8.0 第 3+4 步装机（充电后执行）

1) 推文件：
   adb push service.sh        /data/local/tmp/v80s4_service.sh
   adb push post-fs-data.sh   /data/local/tmp/v80s4_postfs.sh
   adb push hitier.sh         /data/local/tmp/v80s4_hitier.sh
   adb push module.prop       /data/local/tmp/v80s4_module.prop
   adb push PLF110_144_Mode.ko.step4  /data/local/tmp/v80s4_ko.ko
   adb push _apply_step4.sh   /data/local/tmp/_apply_step4.sh
   adb push _probe_step4.sh   /data/local/tmp/_probe_step4.sh

2) 装机并重启：
   adb shell su -c "sh /data/local/tmp/_apply_step4.sh"
   adb reboot

3) 测试：
   adb shell su -c "sh /data/adb/modules/plf110_refresh/hitier.sh status"
   adb shell su -c "sh /data/adb/modules/plf110_refresh/hitier.sh 165"
   adb shell su -c "sh /data/local/tmp/_probe_step4.sh"
   ... 160 / 145 / 144 / off

4) 回退：cp /data/local/tmp/ko761_good.ko 回模块 ko 目录 + cp svc761_good.sh 回 service.sh，重启。
