#!/system/bin/sh
[ -f /dev/reverse_wls.pid ] && kill "$(cat /dev/reverse_wls.pid)" 2>/dev/null
echo 0 > /sys/class/qcom-battery/wireless_boost_en 2>/dev/null
echo reverse_wls > /sys/power/wake_unlock 2>/dev/null
rm -f /dev/reverse_wls.pid /data/local/tmp/reverse_wls.log
umount /vendor/etc/izat.conf 2>/dev/null
umount /vendor/lib64/com.qti.feature2.gs.sm8850.so 2>/dev/null
umount /vendor/etc/audio/sku_canoe/audio_module_config_primary.xml 2>/dev/null
rm -f /data/local/tmp/gps_incamera_audio_reversecharge_fix.log /data/local/tmp/gps_incamera_audio_reversecharge_fix_frontcam.log
