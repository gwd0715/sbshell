#!/bin/bash
set -euo pipefail
umask 077
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=/etc/sbshell
CONF=/etc/sing-box
BIN=/usr/bin/sing-box
INIT=/etc/init.d/sing-box
FW=/etc/init.d/sbshell-tproxy
LOCK=/var/run/sbshell.lock
files=(subscription.sha256 mode.conf manual.conf defaults.conf private.conf local.jq network.json office.json upstream.json panel.secret managed.sha256 config.json)
fail() { echo "$*" >&2; exit 1; }
(( EUID == 0 )) || fail '需要 root'
[[ -f /etc/openwrt_release || -x /sbin/procd ]] || fail '仅适用于 OpenWrt'

confirm() {
    local reply
    read -rp "$1 输入 YES 确认 > " reply
    [[ $reply == YES ]] || fail '已取消'
}
finish() {
    local rc=$?
    trap - EXIT HUP INT TERM
    set +e
    if [[ -n ${undo:-} ]]; then
        echo '操作中断，正在回退' >&2
        "$undo" || { echo "自动回退未完成，保留 $work $slot 供恢复" >&2; work=; slot=; }
        rc=1
    fi
    [[ -z ${work:-} ]] || rm -rf "$work"
    [[ -z ${scratch:-} ]] || rm -rf "$scratch"
    [[ -z ${slot:-} ]] || rm -rf "$slot"
    rmdir "$LOCK"
    exit "$rc"
}
begin() {
    local f
    mkdir -p "$ROOT" "$CONF"
    [[ ! -L $ROOT && ! -L $CONF ]] || fail "拒绝托管符号链接目录"
    mkdir "$LOCK" || fail '另一个操作正在进行，请稍后重试'
    undo= work= scratch= slot=
    trap finish EXIT
    trap 'exit 1' HUP INT TERM
    work=$(mktemp -d "$CONF/.sbshell.XXXXXX")
    scratch=$(mktemp -d /tmp/sbshell.XXXXXX)
    for f in "${files[@]}"; do
        [[ ! -L $CONF/$f && ( ! -e $CONF/$f || -f $CONF/$f ) ]] || fail "拒绝覆盖特殊文件 $f"
    done
    cd "$CONF"
    original=$(state_digest)
}
state_digest() {
    local f
    for f in "${files[@]}"; do
        if [[ -f $f ]]; then sha256sum "$f" || return 1; fi
    done
}
running() { [[ -x $INIT ]] && "$INIT" running >/dev/null 2>&1; }
fingerprint() { sha256sum "$INIT" | cut -d' ' -f1; }
adopted() {
    [[ -x $INIT && -s $ROOT/service.sha256 && $(cat "$ROOT/service.sha256") == "$(fingerprint)" ]] ||
        fail '请先用菜单核对现有 procd 及运行路径'
}
mode_of() {
    jq -er '[.inbounds[] | select(.type=="tun" or .type=="tproxy") | .type] |
        if .==["tun"] then "TUN" elif .==["tproxy"] then "TProxy"
        else error("需要且仅能有一个 TUN 或 TProxy 入站") end' "$1"
}
check_config() {
    local cfg=$1 binary=${2:-$BIN}
    "$binary" check -c "$cfg" >/dev/null 2>&1 || fail 'sing-box check 失败，请在本机核对配置和版本'
}
preflight() {
    local mode
    mode=$(mode_of "$1")
    command -v nft >/dev/null || fail '缺少 nftables'
    command -v ip >/dev/null || fail '缺少 ip'
    if nft list chain inet sing-box prerouting_tproxy >/dev/null 2>&1; then
        fail '检测到旧版 TProxy，请先由原管理工具清理'
    fi
    if [[ $mode == TUN ]]; then
        if jq -e 'any(.inbounds[]; .type=="tun" and .auto_redirect==true) and (.route.default_mark!=null or any(.outbounds[]; .routing_mark!=null))' "$1" >/dev/null; then
            fail 'TUN auto_redirect 与显式路由标记冲突'
        fi
        [[ -c /dev/net/tun ]] || fail '缺少 /dev/net/tun，请核对 kmod-tun'
    else
        [[ -x $FW ]] && grep -q sbshell-tproxy-v1 "$FW" && "$FW" enabled && "$FW" running || fail '请先启用本项目 TProxy 配套服务'
        bash "$DIR/configure_tproxy.sh" check "$1"
    fi
}
healthy() {
    local i mode
    mode=$(mode_of "$CONF/config.json") || return 1
    for i in {1..15}; do
        sleep 1
        running || continue
        if [[ $mode == TProxy ]]; then
            nft list chain inet sbshell_tp lan >/dev/null 2>&1 || continue
        elif jq -e '.inbounds[]|select(.type=="tun" and .auto_redirect==true)' "$CONF/config.json" >/dev/null; then
            nft list table inet sing-box >/dev/null 2>&1 || continue
        fi
        sleep 3
        running || continue
        if [[ $mode == TProxy ]]; then
            nft list chain inet sbshell_tp lan >/dev/null 2>&1 || continue
        fi
        if [[ -x $ROOT/healthcheck ]]; then
            timeout 20 "$ROOT/healthcheck" >/dev/null 2>&1 || return 1
        fi
        return 0
    done
    return 1
}
snapshot() {
    local dst=$1 f
    mkdir "$dst"
    for f in "${files[@]}"; do
        if [[ -f $f ]]; then cp "$f" "$dst/$f"; fi
    done
    if [[ -f $INIT ]]; then cp "$INIT" "$dst/procd.reference"; fi
    if [[ -f office.local.json && ! -L office.local.json ]]; then cp office.local.json "$dst/office.local.reference"; fi
    touch "$dst/complete"
}
restore_files() {
    local src=$1 f
    [[ -f $src/complete ]] || return 1
    for f in "${files[@]}"; do
        if [[ -f $src/$f ]]; then
            cp "$src/$f" "$work/.restore" && mv -f "$work/.restore" "$f" || return 1
        else
            rm -f "$f" || return 1
        fi
    done
}
restart_if_needed() {
    if [[ $active == yes ]]; then
        "$INIT" restart && healthy || return 1
    fi
}
revert_settings() {
    restore_files "$work/before" && restart_if_needed
}
commit_settings() {
    local f
    adopted
    check_config "$work/next/config.json"
    preflight "$work/next/config.json"
    active=no
    if running; then
        [[ -s config.json ]] || fail "运行中但缺少旧配置，拒绝替换"
        active=yes
    fi
    now=$(state_digest)
    [[ $now == "$original" ]] || fail '操作期间配置有外部改动，已取消覆盖'
    snapshot "$work/before"
    mkdir -p "$ROOT/backups"
    local auto
    auto=$(mktemp -d "$ROOT/backups/.pending.XXXXXX")
    cp -R "$work/before/." "$auto/"
    local point="auto-$(date +%s)-$$"
    mv "$auto" "$ROOT/backups/$point"
    echo "回退点 $point"
    sha256sum "$work/next/config.json" | cut -d" " -f1 > "$work/next/managed.sha256"
    undo=revert_settings
    restore_files "$work/next"
    restart_if_needed || fail '服务或健康检查失败'
    undo=
    echo "已应用，原运行状态 $active（no 表示未启动）"
    # 只轮换自动快照，手动备份不清理。
    local count=0
    for f in $(ls -1r "$ROOT/backups" | grep -E '^auto-[0-9]+-[0-9]+$'); do
        (( ++count <= 3 )) || rm -rf "$ROOT/backups/$f"
    done
}
