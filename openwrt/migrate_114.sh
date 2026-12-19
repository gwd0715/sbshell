#!/bin/bash
# 仅转换仓库自带的旧模板。新格式和第三方模板交给 sing-box check。
set -eu
jq -e '
  def tun: any(.inbounds[]; .type=="tun") and
    any(.dns.servers[]; .tag=="dns_direct" and .address=="https://223.5.5.5/dns-query") and
    any(.dns.servers[]; .tag=="dns_proxy" and .address=="https://8.8.8.8/dns-query");
  def tproxy: any(.inbounds[]; .type=="tproxy") and
    any(.dns.servers[]; .tag=="dns_direct" and .address=="223.5.5.5") and
    any(.dns.servers[]; .tag=="dns_proxy" and .address=="tls://8.8.8.8");
  if tun or tproxy then
    (if tun then "prefer_ipv6" else "ipv4_only" end) as $strategy
    | .dns.servers = (if tun then [
        {"type":"https","tag":"dns_direct","server":"223.5.5.5","path":"/dns-query"},
        {"type":"https","tag":"dns_proxy","server":"8.8.8.8","path":"/dns-query","detour":"🚀 节点选择"}
      ] else [
        {"type":"udp","tag":"dns_direct","server":"223.5.5.5"},
        {"type":"tls","tag":"dns_proxy","server":"8.8.8.8","detour":"🚀 节点选择"}
      ] end)
    # 国内 TUN 保留双栈，其余 IPv4-only 查询对 AAAA 返回空响应。
    | del(.dns.strategy)
    | .dns.rules |= (map(select(.outbound!="any")) |
        if $strategy=="ipv4_only" then
          [{query_type:"AAAA",action:"predefined",rcode:"NOERROR"}] + .
        else
          map(if .clash_mode=="Global" then
            {clash_mode:"Global",query_type:"AAAA",action:"predefined",rcode:"NOERROR"},.
            elif .rule_set=="geosite-geolocation-!cn" then
            {query_type:"AAAA",action:"predefined",rcode:"NOERROR"},.
            else . end)
        end)
    | .http_clients=[{tag:"rules-direct",domain_resolver:"dns_direct"}]
    | .route.default_http_client="rules-direct"
    | .dns.optimistic={"enabled":true,"timeout":"1m"}
    | .route.default_domain_resolver={"server":"dns_direct","strategy":$strategy}
    | .route.rule_set |= map(if .download_detour=="➡️ 直连" then del(.download_detour) else . end)
    | del(.experimental.clash_api.external_ui_download_detour)
    | (.inbounds[]|select(.type=="tun")).dns_mode="hijack"
  else . end
' "$1"
