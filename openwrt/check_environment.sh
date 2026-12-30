#!/bin/bash
source "$(dirname "$0")/common.sh"
echo '只显示运行概况，不显示节点、地址、订阅和密钥。'
echo "架构 $(uname -m)，内核 $(uname -r)"
if [[ -r /etc/openwrt_release ]]; then grep -E '^DISTRIB_(RELEASE|TARGET)=' /etc/openwrt_release || :; fi
for cmd in bash jq curl nft ip sha256sum tar od cmp timeout crontab; do
    command -v "$cmd" >/dev/null || echo "缺少 $cmd"
done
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
        dns_servers:(.dns.servers|length),office_hint:"请另核对 GL DNS 覆盖、VPN 和加速设置",
        panel_lan:(.experimental.clash_api.external_controller // "" | startswith("0.0.0.0")),
        panel_auth:((.experimental.clash_api.secret // "")|length>0)}' "$CONF/config.json" 2>/dev/null || echo '无法解析配置'
fi
if crontab -l 2>/dev/null | grep -E '/etc/sing-box/update-(ui|singbox).sh' >/dev/null; then echo '发现旧 cron，请迁移'; fi
