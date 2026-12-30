#!/bin/bash
# 仅代理指定 LAN 入站的 IPv4，路由器自身及其他接口不打标。
source "$(dirname "$0")/common.sh"
table=10990
pref=10990
mark=0x5342
owner=/var/run/sbshell-tproxy.owner
guard=/var/run/sbshell-tproxy.lock
mkdir "$guard" || exit 1
trap 'rmdir "$guard"' EXIT
trap 'exit 1' HUP INT TERM
exists() { nft list table inet sbshell_tp >/dev/null 2>&1; }
down() {
    [[ -f $owner ]] || return 0
    if exists; then
        nft list table inet sbshell_tp | grep -F 'sbshell-lan-v1' >/dev/null || return 1
        nft delete table inet sbshell_tp || return 1
    fi
    if ip -4 rule show | grep -E "^$pref:.*fwmark $mark .*lookup $table" >/dev/null; then
        ip -4 rule del pref "$pref" fwmark "$mark" lookup "$table" || return 1
    fi
    if ip -4 route show table "$table" 2>/dev/null | grep -F 'local default dev lo' >/dev/null; then
        ip -4 route del local default dev lo table "$table" || return 1
    fi
    rm -f "$owner"
}
if [[ ${1:-} == down ]]; then down; exit; fi
cfg=${2:-$CONF/config.json}
[[ $(mode_of "$cfg") == TProxy ]] || fail '需要 TProxy 入站'
jq -e '.inbounds[] | select(.type=="tproxy" and .listen=="0.0.0.0" and .listen_port==7895)' "$cfg" >/dev/null ||
    fail '配套规则要求 IPv4 端口 7895'
lan=$(cat "$ROOT/lan")
[[ $lan =~ ^[a-zA-Z0-9_.-]{1,15}$ && $lan != lo ]] || fail 'LAN 接口无效'
ip link show dev "$lan" >/dev/null
dns='udp dport 53 return
        tcp dport 53 return'
if jq -e 'any(.route.rules[]; .action=="hijack-dns")' "$cfg" >/dev/null; then
    dns="meta l4proto { tcp, udp } th dport 53 tproxy to :7895 meta mark set $mark accept"
fi
rules() {
    cat <<EOF
table inet sbshell_tp {
    chain lan {
        type filter hook prerouting priority mangle; policy accept;
        iifname != "$lan" return comment "sbshell-lan-v1"
        meta nfproto != ipv4 return
        meta mark != 0 return
        fib daddr type local meta l4proto { tcp, udp } th dport 7895 drop
        $dns
        fib daddr type local return
        ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/4, 240.0.0.0/4 } return
        meta l4proto { tcp, udp } tproxy to :7895 meta mark set $mark accept
    }
}
EOF
}
if [[ -f $owner ]]; then
    if [[ ${1:-check} == check ]]; then exit 0; fi
    if exists && [[ $(cat "$owner") == "$(rules | sha256sum)" ]] &&
       ip -4 rule show | grep -E "^$pref:.*fwmark $mark .*lookup $table" >/dev/null &&
       ip -4 route show table "$table" | grep -F 'local default dev lo' >/dev/null; then exit 0; fi
    down
fi
if exists; then fail '同名防火墙表已存在'; fi
current=$(ip -4 rule show)
if grep -Eq "^$pref:|fwmark $mark([ /]|$)|lookup $table( |$)" <<< "$current" ||
   [[ -n $(ip -4 route show table "$table" 2>/dev/null || true) ]]; then
    fail '策略路由冲突，请保留原规则'
fi
rules | nft -c -f - || fail '请核对 nftables 和 kmod-nft-tproxy'
[[ ${1:-check} != check ]] || exit 0
[[ $1 == up ]] || fail '未知防火墙操作'
rules | sha256sum > "$owner"
if ! ip -4 route add local default dev lo table "$table" ||
   ! ip -4 rule add pref "$pref" fwmark "$mark" lookup "$table" ||
   ! rules | nft -f -; then
    down
    fail 'TProxy 应用失败'
fi
