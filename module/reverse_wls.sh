#!/system/bin/sh
# ワイヤレス逆充電（背面から Qi 機器へ送電）のオン/オフ。
# ストックでは ZteBatteryService が Settings.Global charge_wireless_switch を見て
# /sys/class/qcom-battery/wireless_boost_en に 1/0 を書く。EvolutionX にはこの UI とサービスが
# 無いので、ここで同じノードを書く。送電の可否は ADSP の充電ファームが決め、USB 給電中は受け付けない。
#
# 使い方: reverse_wls.sh toggle|on|off|status|boot
#   watch は on が裏で起動する監視ループ（直接呼ばない）。

MODDIR=${0%/*}
Q=/sys/class/qcom-battery
EN=$Q/wireless_boost_en
USB_ONLINE=/sys/class/power_supply/usb/online
SOC=/sys/class/power_supply/battery/capacity
PIDF=/dev/reverse_wls.pid
LOG=/data/local/tmp/reverse_wls.log
WAKE=reverse_wls

MIN_SOC=20      # 電池残量がこれ以下なら止める（%）
IDLE_SEC=60     # 受電機器が載っていない状態がこれだけ続いたら止める（秒）
POLL=2

log() { echo "$(date '+%m-%d %T') $*" >> "$LOG"; }

running() { [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null; }

usb_in() { [ "$(cat "$USB_ONLINE" 2>/dev/null)" = "1" ]; }

soc() { cat "$SOC" 2>/dev/null || echo 0; }

# KernelSU のモジュール一覧に状態を出す（description の先頭に付け外しする）
set_desc() {
    p="$MODDIR/module.prop"
    [ -f "$p" ] || return
    sed -i 's/^description=\[逆充電: [^]]*\] */description=/' "$p"
    [ -n "$1" ] && sed -i "s|^description=|description=[逆充電: $1] |" "$p"
}

stop_boost() {
    echo 0 > "$EN" 2>/dev/null
    echo "$WAKE" > /sys/power/wake_unlock 2>/dev/null
    rm -f "$PIDF"
    set_desc ""
    log "off: $1"
}

do_on() {
    if running; then
        echo "逆充電はすでにオンです。"
        echo "Reverse charging is already on."
        return 0
    fi
    if [ ! -w "$EN" ]; then
        echo "このカーネルには $EN がありません。"
        echo "This kernel has no $EN."
        return 1
    fi
    if usb_in; then
        echo "USB 給電中は逆充電を使えません。ケーブルを抜いてから押してください。"
        echo "Reverse charging does not work while USB power is connected. Unplug the cable and press again."
        return 1
    fi
    s=$(soc)
    if [ "$s" -le "$MIN_SOC" ]; then
        echo "電池残量が ${s}% です（${MIN_SOC}% 以下では使えません）。"
        echo "Battery is at ${s}% (needs more than ${MIN_SOC}%)."
        return 1
    fi
    echo 1 > "$EN"
    sleep 1
    if [ "$(cat "$EN" 2>/dev/null)" != "1" ]; then
        echo 0 > "$EN" 2>/dev/null
        echo "充電ファームがオンを受け付けませんでした。"
        echo "The charger firmware refused to turn it on."
        log "on rejected by firmware (state=$(cat $Q/wls_boost_state 2>/dev/null))"
        return 1
    fi
    setsid sh "$0" watch < /dev/null > /dev/null 2>&1 &
    set_desc "オン / Reverse charging: ON"
    log "on (soc=${s}%)"
    echo "逆充電をオンにしました。背面中央に機器を載せてください。"
    echo "${IDLE_SEC} 秒間載せないか、電池が ${MIN_SOC}% 以下になるか、USB を挿すと自動でオフになります。"
    echo ""
    echo "Reverse charging is on. Place the device on the center of the back."
    echo "It turns off by itself after ${IDLE_SEC} s with nothing on the back, at ${MIN_SOC}% battery or less, or when USB is plugged in."
}

do_off() {
    if running; then
        kill "$(cat "$PIDF")" 2>/dev/null
        sleep 1
    fi
    stop_boost "manual"
    echo "逆充電をオフにしました。"
    echo "Reverse charging is off."
}

do_watch() {
    echo $$ > "$PIDF"
    echo "$WAKE" > /sys/power/wake_lock 2>/dev/null
    trap 'stop_boost "killed"; exit 0' TERM INT
    idle=0
    reason=""
    while :; do
        sleep "$POLL"
        if [ "$(cat "$EN" 2>/dev/null)" != "1" ]; then
            reason="firmware stopped (state=$(cat $Q/wls_boost_state 2>/dev/null))"; break
        fi
        if usb_in; then reason="usb plugged"; break; fi
        s=$(soc)
        if [ "$s" -le "$MIN_SOC" ]; then reason="battery ${s}%"; break; fi
        if [ "$(cat $Q/wls_boost_connect 2>/dev/null)" = "1" ]; then
            idle=0
        else
            idle=$((idle + POLL))
            if [ "$idle" -ge "$IDLE_SEC" ]; then reason="no receiver for ${IDLE_SEC}s"; break; fi
        fi
    done
    stop_boost "$reason"
}

do_status() {
    if running; then st="オン / ON"; else st="オフ / OFF"; fi
    echo "逆充電 / Reverse charging: $st"
    echo "送電 / TX: connect=$(cat $Q/wls_boost_connect 2>/dev/null) vout=$(cat $Q/wls_boost_vout 2>/dev/null)mV iout=$(cat $Q/wls_boost_iout 2>/dev/null)mA temp=$(cat $Q/wls_boost_dietemp 2>/dev/null)C"
    echo "電池 / Battery: $(soc)%  USB: $(cat "$USB_ONLINE" 2>/dev/null)"
}

case "$1" in
    on) do_on ;;
    off) do_off ;;
    toggle) if running; then do_off; else do_on; fi ;;
    watch) do_watch ;;
    status) do_status ;;
    boot)
        # 起動直後は必ずオフにそろえる（前回の状態表示も消す）
        echo 0 > "$EN" 2>/dev/null
        rm -f "$PIDF"
        set_desc ""
        ;;
    *) echo "usage: $0 toggle|on|off|status"; exit 2 ;;
esac
