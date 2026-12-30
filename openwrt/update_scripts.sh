#!/bin/bash
set -eu
read -rp '输入完整提交 SHA、main 或 previous 回退，留空取消 > ' ref
[[ -n $ref ]] || exit 0
[[ $ref != main ]] || ref=
exec bash "$(dirname "$0")/../sbshall.sh" "$ref"
