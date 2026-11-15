#!/system/bin/sh
# KernelSU のモジュール一覧の「アクション」ボタン: ワイヤレス逆充電のオン/オフを切り替える。
MODDIR=${0%/*}
sh "$MODDIR/reverse_wls.sh" toggle
