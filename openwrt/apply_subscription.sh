#!/bin/bash
set -eu
umask 077
cd /etc/sing-box
service=/etc/init.d/sing-box
work=$(mktemp -d .update.XXXXXX)
rollback=no
cleanup() {
    result=$?
    trap - EXIT HUP INT TERM
    if [[ $rollback == yes ]]; then
        echo "更新失败，恢复原配置" >&2
        if [[ -f "$work/old" ]]; then
            mv -f "$work/old" config.json || exit 1
            "$service" restart || echo "原服务重启失败" >&2
        else
            rm -f config.json
            "$service" stop || true
        fi
    fi
    rm -rf "$work"
    rmdir /tmp/sbshell-update.lock
    exit "$result"
}
mkdir /tmp/sbshell-update.lock || { rmdir "$work"; exit 1; }
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [[ -f config.json && ${1:-} != preview ]]; then
    cp -p config.json "$work/old"
    cp "$work/old" "$work/backup"
    mv -f "$work/backup" config.json.backup
fi
if [[ ${1:-} == current ]]; then
    cp config.json "$work/new"
else
    backend=$(sed -n 's/^BACKEND_URL=//p' manual.conf)
    subscription=$(sed -n 's/^SUBSCRIPTION_URL=//p' manual.conf)
    template=$(sed -n 's/^TEMPLATE_URL=//p' manual.conf)
    url=${template:?}
    if [[ -n $backend && -n $subscription ]]; then
        url="$backend/config/$subscription&file=$template"
    elif [[ ${1:-} != setup ]]; then
        echo "缺少订阅参数" >&2
        exit 1
    fi
    curl -fsSL --connect-timeout 10 --max-time 30 "$url" -o "$work/new"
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
# 旧的订阅转换后端仍可能返回旧格式。只对本仓库的旧模板启用迁移。
if [[ ${1:-} != current && $template =~ /gwd0715/sbshell/(refs/heads/)?main/config_template/config_(tun|tproxy)\.json$ ]] &&
   [[ $(sing-box version | head -n1) == "sing-box version 1.14."* ]]; then
    bash /etc/sing-box/scripts/migrate_114.sh "$work/new" > "$work/migrated"
    mv "$work/migrated" "$work/new"
fi
# 可选的本机 sing-box 配置调整，在订阅和私人节点合并后执行。
if [[ -f local.jq ]]; then
    jq -e -f local.jq "$work/new" > "$work/adjusted"
    mv "$work/adjusted" "$work/new"
fi
sing-box check -c "$work/new"
[[ ${1:-} != preview ]] || exit 0
rollback=yes
mv -f "$work/new" config.json
if [[ ${1:-} != setup ]]; then
    "$service" restart
    sleep 4
    "$service" running
fi
rollback=no
echo "配置更新成功"
