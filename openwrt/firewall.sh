#!/bin/bash
source "$(dirname "$0")/common.sh"
fw() { bash "$DIR/configure_tproxy.sh" "$@"; }
# 7895 = 0x1ED7。只在 TCP 处于 LISTEN 且 UDP 端口已绑定时接管。
listening() {
    local proto=$1 state=$2 f
    for f in /proc/net/"$proto" /proc/net/"${proto}6"; do
        [[ -r $f ]] || continue
        if awk -v state="$state" '$2 ~ /:1ED7$/ && $4==state {seen=1} END {exit !seen}' "$f"; then return 0; fi
    done
    return 1
}
case ${1:-} in
    watch)
        trap 'exit 0' TERM INT
        trap 'fw down' EXIT
        while :; do
            if running && [[ $(mode_of "$CONF/config.json" 2>/dev/null) == TProxy ]] &&
               [[ $(fingerprint) == "$(cat "$ROOT/service.sha256")" ]] &&
               listening tcp 0A && listening udp 07; then
                fw up || { fw down || true; sleep 5; }
            elif [[ -f /var/run/sbshell-tproxy.owner ]]; then
                fw down || true
            fi
            sleep 2
        done
        ;;
    manage)
        begin
        adopted
        if [[ -e $FW || -L $FW ]]; then
            grep -q 'sbshell-tproxy-v1' "$FW" || fail '已有其他同名服务'
            if "$FW" enabled; then
                if running && [[ $(mode_of config.json) == TProxy ]]; then
                    fail '请先停服或切换到 TUN'
                fi
                confirm '停用并清理本项目 TProxy 配套服务？'
                "$FW" stop
                "$FW" disable
                fw down
                exit 0
            fi
        fi
        read -rp '输入可信 LAN 设备名，例如 br-lan > ' lan
        [[ $lan =~ ^[a-zA-Z0-9_.-]{1,15}$ && $lan != lo ]] || fail '接口无效'
        ip link show dev "$lan" >/dev/null
        confirm "仅接管 $lan 的未打标 IPv4，启用独立守护服务？"
        echo "$lan" > "$work/lan"
        mv "$work/lan" "$ROOT/lan"
        cp "$DIR/tproxy.init" "$work/init"
        chmod 755 "$work/init"
        mv "$work/init" "$FW"
        "$FW" enable
        "$FW" restart
        ;;
    *) fail '需要 manage 或 watch' ;;
esac
