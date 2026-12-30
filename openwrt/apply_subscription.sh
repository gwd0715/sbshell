#!/bin/bash
source "$(dirname "$0")/common.sh"
action=${1:-apply}
begin
[[ $("$BIN" version | awk 'NR==1{print $3}') =~ ^1\.14\.[0-9]+$ ]] || fail '订阅转换仅支持稳定版 1.14.x'
if [[ $action == cron || $action == network || $action == office ]]; then
    [[ -s managed.sha256 && -s config.json && $(cat managed.sha256) == "$(sha256sum config.json | cut -d' ' -f1)" ]] ||
        fail '配置在外部改动或尚未托管，暂停覆盖，请先备份并核对'
fi
if [[ $action == cron ]]; then
    [[ -s manual.conf && -s subscription.sha256 && $(cat subscription.sha256) == "$(sha256sum manual.conf | cut -d' ' -f1)" ]] ||
        fail '自动任务暂停，请先手动确认订阅来源'
fi
next=$work/next
snapshot "$next"
case $action in
    setup)
        old=manual.conf
        [[ -s $old ]] || old=defaults.conf
        bash "$DIR/manual_input.sh" "$next/manual.conf" "$old"
        ;;
    network)
        read -rp 'DNS 归属 router（保留路由器）或 hijack（由 sing-box 接管）> ' dns
        read -rp '输入 ipv4 或 dual（双栈仅支持 TUN）> ' ip
        jq -n --arg dns "$dns" --arg ip "$ip" '{dns:$dns,ip:$ip}' > "$next/network.json"
        ;;
    office)
        if [[ -f office.json ]]; then
            confirm '关闭办公分流并删除生效副本？备份仍保留。'
            rm "$next/office.json"
        else
            [[ -s office.local.json ]] || fail '请先按文档创建本地 office.local.json'
            cp office.local.json "$next/office.json"
        fi
        ;;
    preview|apply|current|cron) ;;
    *) fail '未知订阅操作' ;;
esac
if [[ $action == current ]]; then
    [[ ! -s office.json ]] || fail '导入前请先关闭办公策略，避免重复叠加'
    rm -f "$next/subscription.sha256"
    cp config.json "$next/upstream.json"
elif [[ $action == network || $action == office ]]; then
    [[ -s $next/upstream.json ]] || fail '请先导入当前配置或更新订阅'
else
    sha256sum "$next/manual.conf" | cut -d" " -f1 > "$next/subscription.sha256"
    field() { sed -n "s/^$1=//p" "$next/manual.conf"; }
    backend=$(field BACKEND_URL)
    subscription=$(field SUBSCRIPTION_URL)
    template=$(field TEMPLATE_URL)
    # 旧版把裸主机名交给 curl 猜协议。只为明确的主机名补 HTTPS。
    if [[ $backend =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*(:[0-9]{1,5})?/?$ ]]; then
        backend=https://$backend
        echo '旧版后端按 HTTPS 访问，不回落到明文。'
    fi
    url=$template
    if [[ -n $backend || -n $subscription ]]; then
        [[ $backend == https://* && -n $subscription && $template == https://* && $backend != *'@'* && $backend != *'?'* && $backend != *'#'* ]] || fail '后端和订阅必须配对，模板须为 HTTPS'
        url="${backend%/}/config/$subscription&file=$template"
    fi
    [[ $url == https://* && $url != *[[:space:]]* && $url != *'"'* && $url != *'\'* ]] || fail '需要有效 HTTPS 链接'
    # curl 从标准输入读取 URL，避免订阅信息出现在进程列表或 cron 日志中。
    printf 'url = "%s"\n' "$url" | curl -q -gfsL --proto '=https' --proto-redir '=https' \
        --max-time 60 --connect-timeout 10 --config - -o "$next/upstream.json" || fail '订阅下载失败'
fi
single() {
    jq -es 'if length==1 and (.[0]|type)=="object" then .[0] else error("需要单个 JSON 对象") end' "$1"
}
single "$next/upstream.json" > "$work/new"
if [[ $action != current && $action != network && $action != office ]]; then
    jq -e 'any(.outbounds[]; (.server|type)=="string" and .server!="")' "$work/new" >/dev/null ||
        fail '订阅中没有可用服务器，保留原配置'
fi
if jq -e 'any(.dns.servers[]?; has("address"))' "$work/new" >/dev/null; then
    if [[ $action != current && $action != network && $action != office &&
          ! $template =~ /gwd0715/sbshell/[^?]+/config_template/(mt3600_)?config_(tun|tproxy)\.json([?].*)?$ ]]; then
        fail '第三方旧格式请先手动迁移'
    fi
    bash "$DIR/migrate_114.sh" "$work/new" > "$work/migrated"
    mv "$work/migrated" "$work/new"
fi
# private.conf 为本地 JSON，包含 group 和单个 outbound，不发送给订阅后端。
if [[ -e private.conf ]]; then
    jq -es --slurpfile p private.conf '
        if length != 1 or ($p|length) != 1 then error("配置数量异常") else .[0] end
        | $p[0].outbound as $node | $node.tag as $tag | $p[0].group as $group
        | if ($tag|type) != "string" or $tag == "" or ($group|type) != "string"
             or ([.outbounds[] | select(.type=="selector" and .tag==$group)]|length)!=1
             or any(.outbounds[]; .tag==$tag and .!=$node)
          then error("私人节点标签冲突或选择组不存在") else . end
        | if any(.outbounds[]; .tag != $tag and (.server | type) == "string" and .server != "")
          then . else error("订阅中没有机场节点，保留原配置") end
        | if any(.outbounds[]; .tag==$tag) then . else .outbounds += [$node] end
        | (.outbounds[] | select(.tag==$group).outbounds) |=
            (if index($tag) then . else .+[$tag] end)
    ' "$work/new" > "$work/merged"
    mv "$work/merged" "$work/new"
fi

if [[ -f local.jq ]]; then
    jq -e -f local.jq "$work/new" > "$work/adjusted"
    single "$work/adjusted" > "$work/new"
fi
if [[ ! -s $next/panel.secret ]]; then
    # 精简版固件也有 sha256sum，无需 od、xxd 或 openssl。
    head -c 32 /dev/urandom > "$scratch/random"
    [[ $(wc -c < "$scratch/random") -eq 32 ]] || fail '随机源不可用'
    sha256sum "$scratch/random" | cut -d' ' -f1 > "$next/panel.secret"
fi
grep -Eq '^[0-9a-f]{64}$' "$next/panel.secret" || fail '本地面板密钥格式错误'
net=/dev/null
office=/dev/null
[[ ! -f $next/network.json ]] || net=$next/network.json
[[ ! -f $next/office.json ]] || office=$next/office.json
jq -e --slurpfile net "$net" --slurpfile workplace "$office" --rawfile secret "$next/panel.secret" \
    -f "$DIR/policy.jq" "$work/new" > "$work/output"
single "$work/output" > "$next/config.json"
mode=$(mode_of "$next/config.json")
echo "MODE=$mode" > "$next/mode.conf"
check_config "$next/config.json"
jq '{inbounds:[.inbounds[]|{type,dns_mode,auto_redirect}],outbounds:(.outbounds|length),
    dns_servers:(.dns.servers|length),routes:(.route.rules|length)}' "$next/config.json"
echo '重建会将控制面板和 mixed/HTTP/SOCKS 代理限制到回环，原 LAN 访问可能中断。'
if [[ $action == preview ]]; then
    echo '预览结束，未应用配置。'
    exit 0
fi
if [[ $action == cron ]]; then
    [[ -s config.json && $(mode_of config.json) == "$mode" ]] || fail '定时任务不允许切换模式'
    [[ -s upstream.json && -s panel.secret && -s manual.conf ]] || fail '请先手动导入并确认配置'
    if cmp -s config.json "$next/config.json"; then exit 0; fi
else
    confirm "整份替换配置并同步 $mode，已运行的服务将重启，手工修改请放入 local.jq。"
fi
commit_settings
