#!/bin/bash
# 只写候选文件，不打印 URL 或令牌。默认值和手动来源共用输入逻辑。
source "$(dirname "$0")/common.sh"
dst=$1
old=$2
input() {
    local key=$1 label=$2 value
    local backend_scheme backend_base backend_implicit
    IFS= read -rsp "$label（留空沿用，- 清空）> " value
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
    if [[ $key == BACKEND_URL && -n $value ]]; then
        parse_backend "$value" || fail '转换后端格式无效，请核对协议、主机、端口和路径'
        if [[ $backend_scheme == http ]]; then
            echo 'HTTP 会明文传输订阅信息，请确认网络和后端可信。' >&2
        fi
    fi
    printf '%s=%s\n' "$key" "$value" >> "$dst"
}
: > "$dst"
echo '转换后端可含端口和路径，省略协议时使用 HTTP。直接配置请清空后端和订阅。' >&2
input BACKEND_URL '转换后端 http:// 或 https://'
input SUBSCRIPTION_URL '订阅地址，直接配置请清空'
input TEMPLATE_URL 'HTTPS 模板或完整配置链接'
