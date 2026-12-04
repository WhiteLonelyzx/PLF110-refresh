05-设置APK分析 · 索引

ColorOS 设置页「屏幕刷新率」的反编译与源码级分析，用来确定我们注入行的落点：

  ScreenRefreshRateFragment.java      页面逻辑（行、点击、打勾）
  ScreenRefreshRateController.java    控制器（厂商调档、override）
  ScreenRefreshRateAppPreLoad.java    应用级刷新率预载
  ScreenRefreshUtils.java             工具函数
  ScreenRefreshEnum.java              枚举
  dexdump-*.txt                       反编译原始 dump
  screen_refresh_rate_preferences_解码.txt  布局 XML 解码

结论已固化为：我们只在 refresh_rate_category 里追加自己的行，厂商三行接管命名，不碰其逻辑。
