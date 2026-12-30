#!/bin/bash
# 从系统日志提取时间、级别和事件类型。原始日志可能有节点名、地址及订阅密钥。
set -euo pipefail
command -v logread >/dev/null || { echo '系统未提供 logread'; exit 1; }
logread 2>/dev/null | awk -v filter="${1:-all}" '
/sing-box|sbshell/ {
    s=tolower($0)
    if (s ~ /error|fatal|fail|panic|[.]err |失败/) level="错误"
    else if (s ~ /warn|timeout|refused|超时/) level="警告"
    else if (filter=="warn") next
    else level="信息"
    if (s ~ /dns|resolve/) label="DNS"
    else if (s ~ /tproxy/) label="TProxy"
    else if (s ~ /tun([^a-z]|$)/) label="TUN"
    else if (s ~ /rule.set/) label="规则集"
    else if (s ~ /订阅|subscription/) label="订阅"
    else if (s ~ /start|stop|exit|respawn/) label="服务"
    else if (s ~ /connection|dial|connect/) label="连接"
    else label="其他"
    stamp="--:--:--"
    if (match(substr($0,1,32),/[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/)) stamp=substr($0,RSTART,RLENGTH)
    rows[n%30]=stamp "   " level "   " label
    n++
}
END {
    if (!n) print "没有匹配的系统日志"
    for(i=(n>30?n-30:0);i<n;i++) print rows[i%30]
}'
