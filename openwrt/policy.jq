# DNS 归属和双栈仅由本地选项决定。每次从未应用策略的上游配置重建。
def nonempty_strings: type=="array" and length>0 and all(.[]; type=="string" and length>0);
def has6: contains(":");
def network($n):
  if ($n.dns!="router" and $n.dns!="hijack") or ($n.ip!="ipv4" and $n.ip!="dual")
  then error("无效网络策略") else . end
  | if any(.inbounds[]; .type=="tproxy") and $n.ip=="dual"
    then error("内置 TProxy 只支持 IPv4") else . end
  | if any(.outbounds[]; .type=="direct" and .tag=="➡️ 直连") then .
    else error("网络策略要求直连出站，请先对齐模板") end
  # PPPoE 重拨后由内核默认路由决定出口，尊重手工绑定的接口。
  | if .route.default_interface==null and .route.auto_detect_interface==null
    then .route.auto_detect_interface=true else . end
  # 仅替换无附加条件的全局 DNS 规则，保留按域名、设备或源网段限定的规则。
  | .route.rules |= map(select(
      ((.action=="hijack-dns" and ((keys-["action","port","protocol"])|length)==0)
       or (.port==53 and .outbound=="➡️ 直连" and ((keys-["action","port","outbound"])|length)==0))|not))
  | def special_dns: .action=="hijack-dns" or .port==53;
    .route.rules = ([{action:"sniff"}] + [.route.rules[]|select(special_dns)] + [
      (if $n.dns=="router" then {port:53,outbound:"➡️ 直连"}
       else {port:53,action:"hijack-dns"} end)] + [.route.rules[]|select(.action!="sniff" and (special_dns|not))])
  | (.inbounds[] | select(.type=="tun")) |= (
      .address |= (if type=="string" then [.] else . end) |
      .dns_mode=(if $n.dns=="router" then "disabled" else "hijack" end)
      | .auto_route=true | .auto_redirect=true
      | .address = ([.address[] | select(has6|not)] + (if $n.ip=="dual" then ["fdfe:dcba:9876::1/126"] else [] end))
      | .route_address = (["0.0.0.0/1","128.0.0.0/1"] + (if $n.ip=="dual" then ["::/1","8000::/1"] else [] end)))
  | if (.route.default_domain_resolver|type)=="string" then
      .route.default_domain_resolver={server:.route.default_domain_resolver} else . end
  | .dns.rules |= map(select((.query_type=="AAAA" and .action=="predefined" and .rcode=="NOERROR" and ((keys-["query_type","action","rcode"])|length)==0)|not))
  | if $n.ip=="ipv4" then
      .dns.rules = [{query_type:"AAAA",action:"predefined",rcode:"NOERROR"}] + .dns.rules
      | .route.default_domain_resolver.strategy="ipv4_only"
    else .route.default_domain_resolver.strategy="prefer_ipv4" end;

def office($o):
  if ($o.domain_suffix|nonempty_strings) and any(.outbounds[]; .tag==$o.outbound)
     and any(.dns.servers[]; .tag==$o.dns_server)
     and ($o.ip_cidr==null or ($o.ip_cidr|nonempty_strings))
  then . else error("办公域名、出站或 DNS 无效") end
  | .dns.rules = ([.dns.rules[]|select(.query_type=="AAAA" and .action=="predefined")] +
      [{domain_suffix:$o.domain_suffix,server:$o.dns_server}] +
      [.dns.rules[]|select((.query_type=="AAAA" and .action=="predefined")|not)])
  | def early: .action=="sniff" or .action=="hijack-dns" or .port==53;
    .route.rules = ([.route.rules[]|select(early)] +
      [{domain_suffix:$o.domain_suffix,outbound:$o.outbound},
       (if $o.ip_cidr then {ip_cidr:$o.ip_cidr,outbound:$o.outbound} else empty end)] +
      [.route.rules[]|select(early|not)]);

if ($net|length)==1 then network($net[0]) elif $net==[] then . else error("网络配置数量异常") end
| if ($workplace|length)==1 then office($workplace[0]) elif $workplace==[] then . else error("办公配置数量异常") end
| if .experimental.clash_api.external_controller then
    .experimental.clash_api.external_controller="127.0.0.1:9095"
    | .experimental.clash_api.secret=($secret|rtrimstr("\n"))
    | .experimental.clash_api.external_ui="/etc/sing-box/ui"
    | .experimental.clash_api.external_ui_download_url="https://github.com/Zephyruso/zashboard/archive/refs/heads/gh-pages.zip"
    | del(.experimental.clash_api.access_control_allow_origin,.experimental.clash_api.access_control_allow_private_network)
  else . end
| (.inbounds[]|select(.type=="mixed" or .type=="http" or .type=="socks")).listen="127.0.0.1"
| if any(.outbounds[]; has("filter") or any(.outbounds[]?; .=="{all}"))
  then error("需要由可信订阅后端先展开模板") else . end
