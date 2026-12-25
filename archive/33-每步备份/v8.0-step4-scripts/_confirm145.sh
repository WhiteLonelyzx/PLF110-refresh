#!/system/bin/sh
# 模拟 APK 点「确认保留」后应有的写入
settings put secure plf110_high_rate 145
settings put secure plf110_high_trusted 145
settings put secure plf110_high_trial_until 0
settings put secure plf110_high_state ok
echo "rate=$(settings get secure plf110_high_rate) trusted=$(settings get secure plf110_high_trusted) trial=$(settings get secure plf110_high_trial_until) state=$(settings get secure plf110_high_state)"
