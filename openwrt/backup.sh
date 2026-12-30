#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
mkdir -p "$ROOT/backups"
case ${1:-save} in
    save)
        id=manual-$(date +%s)-$$
        snapshot "$ROOT/backups/$id"
        echo "$ROOT/backups/$id"
        ;;
    restore)
        ls -1 "$ROOT/backups"
        read -rp '请输入完整备份名 > ' id
        [[ $id =~ ^(manual|auto)-[0-9]+-[0-9]+$ ]] || fail '备份名无效'
        src="$ROOT/backups/$id"
        [[ -f $src/complete && -f $src/config.json ]] || fail '无完整配置'
        if jq -e '(.experimental.clash_api.external_controller // "" | startswith("0.0.0.0")) or
            any(.inbounds[]; .type=="mixed" and .listen=="0.0.0.0")' "$src/config.json" >/dev/null; then
            echo '警告，备份含对外监听的控制面板或混合代理，请先核对访问限制。'
        fi
        confirm '将还原配置、订阅、本地规则等文件，保留当前 procd、内核和自启策略。'
        cp -R "$src" "$work/next"
        mode=$(mode_of "$work/next/config.json")
        echo "MODE=$mode" > "$work/next/mode.conf"
        commit_settings
        ;;
    *) fail '需要 save 或 restore' ;;
esac
