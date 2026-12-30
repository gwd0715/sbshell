#!/bin/bash
# 由调用方限定模板来源。拒绝丢弃自定义 DNS 或 HTTP 客户端。
set -eu
jq -e '
  def tun: any(.inbounds[]; .type=="tun") and
    any(.dns.servers[]; .tag=="dns_direct" and .address=="https://223.5.5.5/dns-query") and
    any(.dns.servers[]; .tag=="dns_proxy" and .address=="https://8.8.8.8/dns-query");
  def tproxy: any(.inbounds[]; .type=="tproxy") and
    any(.dns.servers[]; .tag=="dns_direct" and .address=="223.5.5.5") and
    any(.dns.servers[]; .tag=="dns_proxy" and .address=="tls://8.8.8.8");
  if tun or tproxy then
    if any(.dns.servers[]; (.tag as $tag | ["dns_direct","dns_proxy","resolver","ipv6dns"] | index($tag))==null)
       or .http_clients!=null or .route.default_domain_resolver!=null
    then error("自定义解析配置需要手动迁移") else . end
    | "ipv4_only" as $strategy
    | .dns.servers = (if tun then [
        {"type":"https","tag":"dns_direct","server":"223.5.5.5","path":"/dns-query"},
        {"type":"https","tag":"dns_proxy","server":"8.8.8.8","path":"/dns-query","detour":"🚀 节点选择"}
      ] else [
        {"type":"udp","tag":"dns_direct","server":"223.5.5.5"},
        {"type":"tls","tag":"dns_proxy","server":"8.8.8.8","detour":"🚀 节点选择"}
      ] end)
    | del(.dns.strategy)
    | .dns.rules |= ([{query_type:"AAAA",action:"predefined",rcode:"NOERROR"}] +
        map(select(.outbound!="any")))
    | .route.rules |= map(select(.port_range!="3000:") |
        if .action=="hijack-dns" then {port:53,outbound:"➡️ 直连"} else . end)
    | .route.rule_set |= map(if (.url // "" | startswith("https://gh-proxy.com/https://"))
        then .url |= ltrimstr("https://gh-proxy.com/") else . end)
    | .http_clients=[{tag:"rules-direct",domain_resolver:"dns_direct"}]
    | .route.default_http_client="rules-direct"
    | .dns.optimistic={"enabled":true,"timeout":"1m"}
    | .route.default_domain_resolver={"server":"dns_direct","strategy":$strategy}
    | .route.rule_set |= map(if .download_detour=="➡️ 直连" then del(.download_detour) else . end)
    | del(.experimental.clash_api.external_ui_download_detour)
    | (.inbounds[]|select(.type=="tun")).dns_mode="disabled"
  else . end
' "$1"
