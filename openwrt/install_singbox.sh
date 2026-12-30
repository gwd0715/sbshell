#!/bin/bash
# 官方稳定版二进制，只管理手动部署的普通文件。
source "$(dirname "$0")/common.sh"
begin
action=${1:-upgrade}
previous=/usr/bin/.sbshell-previous
[[ ! -L $BIN && ( ! -e $BIN || -x $BIN && -f $BIN ) ]] || fail '不能替换链接或特殊文件'
[[ ! -L $previous && ( ! -e $previous || -f $previous ) ]] || fail '回退路径异常'
if [[ -e $BIN ]]; then
    if { command -v opkg >/dev/null && opkg search "$BIN" 2>/dev/null | grep -F "$BIN"; } ||
       { command -v apk >/dev/null && apk info --who-owns "$BIN" >/dev/null 2>&1; }; then
        fail '内核属于软件包，请用原包管理器升级'
    fi
    "$BIN" version | sed -n '1p'
fi
if [[ -e $INIT ]]; then adopted; fi
available() { df -Pk "$1" | awk 'END {print $4}'; }
download() {
    curl -q -fLsS --proto '=https' --proto-redir '=https' --connect-timeout 15 \
        --max-time 300 --retry 2 "$1" -o "$2"
}
case $action in
    upgrade)
        case $(uname -m) in
            aarch64|arm64) arch=arm64 ;;
            x86_64) arch=amd64 ;;
            i?86) arch=386 ;;
            armv7*) arch=armv7 ;;
            armv6*) arch=armv6 ;;
            riscv64) arch=riscv64 ;;
            *) fail '无法安全推断架构和 ABI，请手动安装官方内核' ;;
        esac
        download https://api.github.com/repos/SagerNet/sing-box/releases/latest "$scratch/release"
        version=$(jq -er 'select(.draft==false and .prerelease==false) | .tag_name' "$scratch/release")
        [[ $version =~ ^v1\.14\.[0-9]+$ ]] || fail '最新版本超出已支持的 1.14 稳定系列，需先审查迁移'
        if [[ -x $BIN ]]; then
            current=$("$BIN" version | awk 'NR==1 {print $3}')
            if [[ v$current == "$version" ]]; then echo '已是该稳定版'; exit 0; fi
            [[ $current =~ ^1\.([0-9]+)\.([0-9]+)$ ]] || fail '无法比较本地版本，请手动核对'
            (( BASH_REMATCH[1] < 14 || ( BASH_REMATCH[1] == 14 && BASH_REMATCH[2] < ${version##*.} ) )) || fail '拒绝自动降级'
        fi
        name=sing-box-${version#v}-linux-$arch
        jq -e --arg name "$name.tar.gz" '.assets[] | select(.name==$name)' "$scratch/release" > "$scratch/asset"
        digest=$(jq -er .digest "$scratch/asset")
        size=$(jq -er .size "$scratch/asset")
        [[ $digest =~ ^sha256:[0-9a-f]{64}$ && $size =~ ^[0-9]+$ ]] || fail '官方摘要或文件大小不可用'
        (( $(available /tmp) > size / 1024 + 8192 )) || fail '/tmp 空间不足'
        confirm "下载官方 $version linux-$arch 并升级？将保留上一版内核。"
        download "https://github.com/SagerNet/sing-box/releases/download/$version/$name.tar.gz" "$scratch/core.gz"
        [[ $(wc -c < "$scratch/core.gz") -eq $size ]] || fail '下载不完整'
        echo "${digest#sha256:}  $scratch/core.gz" | sha256sum -c - || fail '校验失败'
        bytes=$(tar -xzOf "$scratch/core.gz" "$name/sing-box" | wc -c)
        (( bytes > 0 && $(available /usr/bin) > bytes / 1024 + 8192 )) || fail '可用闪存不足'
        ;;
    rollback)
        [[ -x $previous && -f $previous && ! -L $previous ]] || fail '没有上一版'
        (( $(available /usr/bin) > $(wc -c < "$previous") / 1024 + 4096 )) || fail '回退空间不足'
        confirm '切换到上一版内核？'
        ;;
    *) fail '需要 upgrade 或 rollback' ;;
esac

# 候选与备份和运行文件同属一个文件系统，切换只需 rename。
slot=$(mktemp -d /usr/bin/.sbshell.XXXXXX)
cleanup_core() {
    if [[ $had_bin == yes ]]; then
        mv -f "$slot/old" "$BIN" || return 1
    else
        rm -f "$BIN" || return 1
    fi
    restart_if_needed
}
if [[ $action == upgrade ]]; then
    tar -xzOf "$scratch/core.gz" "$name/sing-box" > "$slot/new"
else
    cp "$previous" "$slot/new"
fi
chmod 755 "$slot/new"
reported=$("$slot/new" version | awk 'NR==1 {print $3}')
if [[ $action == upgrade ]]; then [[ v$reported == "$version" ]] || fail '版本不匹配'; fi
if [[ -f config.json ]]; then check_config config.json "$slot/new"; fi
active=no
if running; then
    [[ -f config.json ]] || fail '缺少配置'
    active=yes
fi
had_bin=no
if [[ -f $BIN ]]; then had_bin=yes; ln "$BIN" "$slot/old" || cp -p "$BIN" "$slot/old"; fi
undo=cleanup_core
mv -f "$slot/new" "$BIN"
restart_if_needed || fail '升级后服务未就绪'
undo=
if [[ -f $slot/old ]]; then
    mv -f "$slot/old" "$previous" || { echo "原内核保留于 $slot/old"; slot=; exit 1; }
fi
echo "当前内核 $reported，原运行状态 $active"
