#!/bin/bash
set -eu
if [[ ${1:-} == previous ]]; then
    ref=previous
else
    read -rp '输入完整提交 SHA 或 main，留空取消 > ' ref
fi
if [[ $ref == previous ]]; then
    [[ -s /etc/sbshell/previous ]] || { echo '没有上一版管理脚本'; exit 1; }
    read -rp '切换至上一版管理脚本？输入 YES 确认 > ' reply
    [[ $reply == YES ]] || exit 0
fi
[[ -n $ref ]] || exit 0
[[ $ref != main ]] || ref=
exec bash "$(dirname "$0")/../sbshall.sh" "$ref"
