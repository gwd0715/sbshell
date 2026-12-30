#!/bin/bash
source "$(dirname "$0")/common.sh"
echo '只显示运行概况，不显示节点、地址、订阅和密钥。'
echo "架构 $(uname -m)，内核 $(uname -r)"
if [[ -r /etc/openwrt_release ]]; then grep -E '^DISTRIB_(RELEASE|TARGET)=' /etc/openwrt_release || :; fi
for cmd in bash jq curl nft ip sha256sum tar cmp mktemp crontab; do
    command -v "$cmd" >/dev/null || echo "缺少 $cmd"
done
command -v sha1sum >/dev/null || echo '在线安装使用 GitHub blob 内容比对'
command -v stty >/dev/null || echo '终端宽度由 Bash 提供，未知时使用紧凑菜单'
if [[ -x $ROOT/healthcheck ]] && ! command -v timeout >/dev/null; then echo '健康检查缺少 timeout'; fi
echo "内核归属 $(core_owner)"
df -Pk /tmp /usr/bin /etc | awk 'NR>1 {print "挂载点", $6, "剩余 KiB", $4}'
if [[ -x $BIN ]]; then "$BIN" version | sed -n '1p'; else echo '缺少 sing-box'; fi
if [[ -x $INIT ]]; then
    running && echo '服务运行中' || echo '服务未运行'
    "$INIT" enabled && echo '自启已开' || echo '自启已关'
    [[ -s $ROOT/service.sha256 && $(fingerprint) == "$(cat "$ROOT/service.sha256")" ]] || echo '未确认服务或服务已变化'
else echo '缺少 procd 服务'; fi
[[ -c /dev/net/tun ]] || echo '缺少 TUN 设备'
for name in fw4 sing-box sbshell_tp; do
    nft list table inet "$name" >/dev/null 2>&1 && echo "已存在 inet $name" || echo "未见 inet $name"
done
if ip -6 route show default 2>/dev/null | grep default >/dev/null; then echo '存在 IPv6 默认路由，请核对 IPv6 旁路'; fi
if [[ -s $CONF/config.json ]]; then
    jq '{inbounds:[.inbounds[]|{type,auto_route,auto_redirect,dns_mode}],
        dns_servers:(.dns.servers|length),hijack_rules:([.route.rules[]?|select(.action=="hijack-dns")]|length),
        tun_ipv6:any(.inbounds[]?; .type=="tun" and ([.address]|flatten|any(.[] | strings; contains(":")))),
        panel_lan:(.experimental.clash_api.external_controller // "" | startswith("0.0.0.0")),
        panel_auth:((.experimental.clash_api.secret // "")|length>0)}' "$CONF/config.json" 2>/dev/null || echo '无法解析配置'
fi
if crontab -l 2>/dev/null | grep -E '/etc/sing-box/update-(ui|singbox).sh' >/dev/null; then echo '发现旧 cron，请迁移'; fi

# 仅读取固件上报的逻辑接口和开关，不显示 IP、账号、DNS 上游或域名。
if command -v uci >/dev/null; then
    for opt in network.wan.proto dhcp.lan.ra 'firewall.@defaults[0].flow_offloading' 'firewall.@defaults[0].flow_offloading_hw'; do
        val=$(uci -q get "$opt" 2>/dev/null || :)
        case $val in 0|1|static|pppoe|dhcp|relay|server|disabled) echo "$opt $val" ;; esac
    done
    if [[ $(uci -q get 'firewall.@defaults[0].flow_offloading' 2>/dev/null) == 1 ]]; then
        echo '流量卸载已配置，若分流异常，请核对 fw4 加速规则。不会自动关闭。'
    fi
fi
for iface in lan wan wan6; do
    ubus call "network.interface.$iface" status 2>/dev/null |
        jq -r --arg name "$iface" '"\($name)  在线 \(.up)  IPv6 地址数 \((.["ipv6-address"]//[])|length)  DNS 数 \((.["dns-server"]//[])|length)"' ||
        echo "$iface 状态未知"
done
if pidof dnsmasq >/dev/null 2>&1; then echo 'dnsmasq 运行中，核对 53 端口的接管方'; fi
if [[ -r $CONF/config.json ]] && ip -6 route show default 2>/dev/null | grep default >/dev/null &&
   jq -e 'any(.inbounds[]?; .type=="tun") and
          (any(.inbounds[]?; .type=="tun" and ([.address]|flatten|any(.[] | strings; contains(":"))))|not)' "$CONF/config.json" >/dev/null; then
    echo '注意，TUN 未配置 IPv6 地址，系统存在 IPv6 默认路由。抑制 AAAA 不会阻止原生 IPv6。'
fi
if [[ -r $CONF/config.json ]] && jq -e '
   any(.inbounds[]?; (.type=="mixed" or .type=="socks" or .type=="http") and
       (.listen=="0.0.0.0" or .listen=="::") and ((.users//[])|length)==0)
   or ((.experimental.clash_api.external_controller//""|startswith("0.0.0.0:") or startswith("[::]:"))
       and (.experimental.clash_api.secret//"")=="")' "$CONF/config.json" >/dev/null; then
    echo '注意，存在未认证的全接口代理或控制面板，请核对可信访问范围。'
fi
