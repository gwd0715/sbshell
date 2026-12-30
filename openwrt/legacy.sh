#!/bin/bash
# 仅接管旧项目生成的入口。配置内容、服务、旧脚本、cron 均不切换。
source "$(dirname "$0")/common.sh"
begin
sb=/usr/bin/sb
profile=/root/.bashrc
pointer=$ROOT/legacy-current
alias_line="alias sb='bash /etc/sing-box/scripts/menu.sh menu'"
[[ -f /usr/bin/sbshell && ! -L /usr/bin/sbshell ]] &&
    grep -Fxq '# sbshell release launcher' /usr/bin/sbshell || fail '请先安装新版 sbshell'
[[ ! -L $profile && ( ! -e $profile || -f $profile ) && ! -L $pointer ]] || fail '入口路径异常'
# 由各自文件系统内的临时文件替换，不在登录时执行配置内容。
replace_rc() {
    local tmp
    tmp=$(mktemp /root/.sbshell.XXXXXX) || return 1
    cp -p "$1" "$tmp" && mv -f "$tmp" "$profile" || { rm -f "$tmp"; return 1; }
}
previous_entry() {
    cp -p "$point/sb" "$slot/old" && mv -f "$slot/old" "$sb" || return 1
    if [[ -e $point/bashrc ]]; then replace_rc "$point/bashrc" || return 1; fi
    rm -f "$pointer"
}
new_entry() {
    ln -s sbshell "$slot/link" && mv -f "$slot/link" "$sb" || return 1
    if [[ -e $point/filtered ]]; then replace_rc "$point/filtered" || return 1; fi
    printf '%s\n' "$id" > "$point/pointer" && mv -f "$point/pointer" "$pointer"
}
slot=$(mktemp -d /usr/bin/.sbshell.XXXXXX)
case ${1:-} in
    take)
        [[ ! -e $pointer ]] || fail '已经迁移'
        printf '%s\n' '#!/bin/bash' 'bash /etc/sing-box/scripts/menu.sh menu' > "$work/expected"
        [[ -f $sb && ! -L $sb ]] && cmp -s "$work/expected" "$sb" || fail '非标准旧版 sb，保留原入口'
        if [[ -f $profile ]]; then
            cp -p "$profile" "$work/original-rc"
            awk -v old="$alias_line" '$0!=old' "$work/original-rc" > "$work/filtered"
            if grep -Eq '^[[:blank:]]*alias[[:blank:]]+(sb|sbshell)=' "$work/filtered"; then
                fail '发现自定义别名，请先人工核对'
            fi
        fi
        confirm '备份后接管旧 sb、去除标准旧别名并将本机订阅和模式文件收紧至 600？不会重启或重建配置。'
        cmp -s "$work/expected" "$sb" || fail '原入口已变化'
        if [[ -e $profile || -e $work/original-rc ]]; then
            cmp -s "$work/original-rc" "$profile" || fail '原登录文件已变化'
        fi
        mkdir -p "$ROOT/backups"
        id=manual-$(date +%s)-$$
        point=$ROOT/backups/$id
        snapshot "$point"
        cp -p "$sb" "$point/sb"
        if [[ -f $profile ]] && grep -Fxq "$alias_line" "$profile"; then
            cp -p "$profile" "$point/bashrc"
            cp "$work/filtered" "$point/filtered"
        fi
        echo "私有备份 $point"
        for f in manual.conf defaults.conf private.conf local.jq mode.conf; do
            if [[ -f $f ]]; then chmod 600 "$f"; fi
        done
        undo=previous_entry
        new_entry
        undo=
        echo '已切换，新登录生效。已登录的 Bash 可执行 unalias sb。'
        ;;
    restore)
        [[ -f $pointer && -L $sb && $(readlink "$sb") == sbshell ]] || fail '没有可还原的标准迁移'
        id=$(cat "$pointer")
        [[ $id =~ ^manual-[0-9]+-[0-9]+$ ]] || fail '备份名异常'
        point=$ROOT/backups/$id
        [[ -f $point/sb && -f $point/complete ]] || fail '缺少备份'
        if [[ -f $point/bashrc ]]; then
            cmp -s "$profile" "$point/filtered" || fail '登录文件已有新改动，请从备份人工合并'
        fi
        confirm '仅还原旧 sb 和原别名？保留新版 sbshell、现有配置和收紧后的文件权限。'
        undo=new_entry
        previous_entry
        undo=
        echo '原入口已恢复，重新登录后生效。'
        ;;
    *) fail '需要 take 或 restore' ;;
esac
