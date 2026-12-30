#!/bin/bash
# 由 apply_subscription.sh 在事务目录中调用，不输出 URL 或令牌。
set -eu
umask 077
dst=$1
old=$2
input() {
    local key=$1 label=$2 value
    read -rsp "$label（留空沿用，- 清空）> " value
    echo >&2
    if [[ -z $value && -f $old ]]; then value=$(sed -n "s/^$key=//p" "$old"); fi
    if [[ $key == TEMPLATE_URL && -z $value && -f $old ]]; then
        case $(sed -n 's/^MODE=//p' mode.conf 2>/dev/null || :) in
            TUN|tun) value=$(sed -n 's/^TUN_TEMPLATE_URL=//p' "$old") ;;
            TProxy|tproxy|TPROXY) value=$(sed -n 's/^TPROXY_TEMPLATE_URL=//p' "$old") ;;
        esac
    fi
    if [[ $value == - ]]; then value=; fi
    [[ $value != *$'\n'* && $value != *$'\r'* ]] || exit 1
    printf '%s=%s\n' "$key" "$value" >> "$dst"
}
: > "$dst"
input BACKEND_URL '可信 HTTPS 后端，直接配置请清空'
input SUBSCRIPTION_URL '订阅地址，直接配置请清空'
input TEMPLATE_URL 'HTTPS 模板或完整配置链接'
