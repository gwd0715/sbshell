#!/bin/bash
# 允许用 sh 引导只有 BusyBox 的固件，后续脚本仍由 Bash 执行。
if [ -z "${BASH_VERSION:-}" ]; then
    if ! command -v bash >/dev/null && [ -f /etc/openwrt_release ] &&
       [ "${SBSHELL_INSTALL_DEPS:-0}" = 1 ] && [ "$(id -u)" = 0 ]; then
        if command -v opkg >/dev/null; then opkg install bash || exit 1
        elif command -v apk >/dev/null; then apk add bash || exit 1; fi
    fi
    command -v bash >/dev/null || { echo '缺少 Bash，允许补包时设置 SBSHELL_INSTALL_DEPS=1'; exit 1; }
    exec bash "$0" "$@"
fi
# OpenWrt 使用独立版本目录。Debian 继续使用原菜单。
if [[ ! -f /etc/openwrt_release ]] && ! grep -qi openwrt /etc/os-release; then
    grep -qi 'debian\|ubuntu\|armbian' /etc/os-release || exit 1
    SCRIPT_DIR=/etc/sing-box/scripts
    DEBIAN_MAIN_SCRIPT_URL=https://raw.githubusercontent.com/gwd0715/sbshell/refs/heads/main/debian/menu.sh
    GREEN= YELLOW= RED= NC=
    echo -e "${GREEN}系统为Debian/Ubuntu/Armbian,支持运行此脚本。${NC}"
    MAIN_SCRIPT_URL="$DEBIAN_MAIN_SCRIPT_URL"
    DEPENDENCIES=("wget" "nftables")

    # 检查 sudo 是否安装
    if ! command -v sudo &> /dev/null; then
        echo -e "${RED}sudo 未安装。${NC}"
        read -rp "是否安装 sudo?(y/n): " install_sudo
        if [[ "$install_sudo" =~ ^[Yy]$ ]]; then
            apt-get update
            apt-get install -y sudo
            if ! command -v sudo &> /dev/null; then
                echo -e "${RED}安装 sudo 失败，请手动安装 sudo 并重新运行此脚本。${NC}"
                exit 1
            fi
            echo -e "${GREEN}sudo 安装成功。${NC}"
        else
            echo -e "${RED}由于未安装 sudo,脚本无法继续运行。${NC}"
            exit 1
        fi
    fi

    # 检查并安装缺失的依赖项
    for DEP in "${DEPENDENCIES[@]}"; do
        if [ "$DEP" == "nftables" ]; then
            CHECK_CMD="nft --version"
        else
            CHECK_CMD="wget --version"
        fi

        if ! $CHECK_CMD &> /dev/null; then
            echo -e "${RED}$DEP 未安装。${NC}"
            read -rp "是否安装 $DEP?(y/n): " install_dep
            if [[ "$install_dep" =~ ^[Yy]$ ]]; then
                sudo apt-get update
                sudo apt-get install -y "$DEP"
                if ! $CHECK_CMD &> /dev/null; then
                    echo -e "${RED}安装 $DEP 失败，请手动安装 $DEP 并重新运行此脚本。${NC}"
                    exit 1
                fi
                echo -e "${GREEN}$DEP 安装成功。${NC}"
            else
                echo -e "${RED}由于未安装 $DEP,脚本无法继续运行。${NC}"
                exit 1
            fi
        fi
    done

    sudo mkdir -p "$SCRIPT_DIR" || exit 1
    sudo chown "$(whoami)":"$(whoami)" "$SCRIPT_DIR" || exit 1
    wget -q -O "$SCRIPT_DIR/menu.sh" "$MAIN_SCRIPT_URL" || exit 1
    exec bash "$SCRIPT_DIR/menu.sh"
fi

set -euo pipefail
umask 077
(( EUID == 0 )) || { echo '请使用 root'; exit 1; }
missing=()
for spec in curl:curl jq:jq sha256sum:coreutils-sha256sum cmp:diffutils mktemp:coreutils-mktemp tar:tar; do
    command -v "${spec%%:*}" >/dev/null || missing+=("${spec#*:}")
done
if [[ ! -s /etc/ssl/certs/ca-certificates.crt && ! -s /etc/ssl/cert.pem ]]; then missing+=(ca-bundle); fi
if (( ${#missing[@]} )); then
    echo "缺少依赖 ${missing[*]}"
    [[ ${SBSHELL_INSTALL_DEPS:-0} == 1 ]] || { echo '允许补包时设置 SBSHELL_INSTALL_DEPS=1'; exit 1; }
    if command -v opkg >/dev/null; then opkg install "${missing[@]}"
    elif command -v apk >/dev/null; then apk add "${missing[@]}"
    else echo '没有可用包管理器'; exit 1; fi
fi
for tool in curl jq sha256sum cmp mktemp tar; do
    command -v "$tool" >/dev/null || { echo "缺少 $tool"; exit 1; }
done
root=/etc/sbshell
repo=gwd0715/sbshell
[[ ! -L $root && ! -L $root/releases ]] || exit 1
mkdir -p "$root/releases"
lock=/var/run/sbshell.lock
mkdir "$lock" || { echo '已有操作正在进行'; exit 1; }
stage=
trap '[[ -z $stage ]] || rm -rf "$stage"; rmdir "$lock"' EXIT
trap 'exit 1' HUP INT TERM
stage=$(mktemp -d "$root/.install.XXXXXX")
fetch() {
    curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
        --connect-timeout 10 --max-time 90 "$1" -o "$2"
}
sha=${1:-}
if [[ $sha == previous ]]; then
    sha=$(cat "$root/previous")
else
    if [[ -z $sha ]]; then
        fetch "https://api.github.com/repos/$repo/commits/main" "$stage/main"
        sha=$(jq -er .sha "$stage/main")
    fi
    [[ $sha =~ ^[0-9a-f]{40}$ ]] || { echo '需要完整提交 SHA'; exit 1; }
    if [[ ${2:-} == --archive ]]; then
        # 仅用于可信管理机从已确认的 Git 提交生成并传输的 tar。
        [[ ${4:-} =~ ^[a-f0-9]{64}$ ]] || exit 1
        cp "$3" "$stage/archive"
        digest=$(sha256sum "$stage/archive")
        [[ ${digest%% *} == "$4" ]] || { echo '传输校验失败'; exit 1; }
        tar -tf "$stage/archive" > "$stage/paths"
        mkdir "$stage/package"
        while read -r file; do
            [[ $file != openwrt/ ]] || continue
            [[ $file == sbshall.sh || $file =~ ^openwrt/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*$ ]] || exit 1
            printf 'local %s\n' "$file" >> "$stage/list"
        done < "$stage/paths"
        tar -xf "$stage/archive" -C "$stage/package"
        [[ -f $stage/package/sbshall.sh && ! -L $stage/package/openwrt ]] || exit 1
        while read -r hash file; do
            [[ -f $stage/package/$file && ! -L $stage/package/$file ]] || exit 1
        done < "$stage/list"
    else
        fetch "https://api.github.com/repos/$repo/git/trees/$sha?recursive=1" "$stage/tree"
        jq -er 'select(.truncated==false) | .tree[] |
            select(.type=="blob" and (.path=="sbshall.sh" or (.path|startswith("openwrt/")))) |
            [.sha,.path] | @tsv' "$stage/tree" > "$stage/list"
        mkdir -p "$stage/package/openwrt"
        while read -r hash file; do
            [[ $file == sbshall.sh || $file =~ ^openwrt/[a-zA-Z0-9_.-]+$ ]] || exit 1
            dest="$stage/package/$file"
            fetch "https://raw.githubusercontent.com/$repo/$sha/$file" "$dest"
            [[ $hash =~ ^[a-f0-9]{40}$ ]] || exit 1
            if command -v sha1sum >/dev/null; then
                actual=$({ printf 'blob %d\0' "$(wc -c < "$dest")"; cat "$dest"; } | sha1sum)
                [[ ${actual%% *} == "$hash" ]] || { echo "校验失败 $file"; exit 1; }
            else
                # 无 sha1sum 时通过指定 blob API 独立取得内容，逐字节核对。
                fetch "https://api.github.com/repos/$repo/git/blobs/$hash" "$stage/blob"
                jq -ej --arg hash "$hash" 'select(.sha==$hash and .encoding=="base64") |
                    .content | split("\n") | join("") | @base64d' "$stage/blob" > "$stage/plain"
                cmp -s "$dest" "$stage/plain" || { echo "内容不匹配 $file"; exit 1; }
            fi
        done < "$stage/list"
    fi
    for f in menu.sh common.sh apply_subscription.sh migrate_114.sh policy.jq install_singbox.sh \
        update_scripts.sh check_environment.sh check_config.sh backup.sh service.sh firewall.sh \
        manual_input.sh set_defaults.sh configure_tproxy.sh clean_nft.sh auto_update.sh update_ui.sh \
        sing-box.init tproxy.init; do
        [[ -s $stage/package/openwrt/$f ]] || { echo "版本不兼容，缺少 $f"; exit 1; }
    done
    if grep -Fq 'source ./display.sh' "$stage/package/openwrt/menu.sh"; then
        for f in display.sh status.sh logs.sh uninstall.sh; do
            [[ -s $stage/package/openwrt/$f ]] || { echo "菜单不完整，缺少 $f"; exit 1; }
        done
    fi
    if grep -Fq 'bash legacy.sh' "$stage/package/openwrt/menu.sh"; then
        [[ -s $stage/package/openwrt/legacy.sh ]] || exit 1
    fi
    [[ ! -L $root/releases/$sha ]] || exit 1
    if [[ -d $root/releases/$sha ]]; then
        while read -r hash file; do
            cmp -s "$stage/package/$file" "$root/releases/$sha/$file" || { echo "本机版本文件已变化 $file"; exit 1; }
        done < "$stage/list"
    else
        mv "$stage/package" "$root/releases/$sha"
    fi
fi
[[ $sha =~ ^[0-9a-f]{40}$ && -s $root/releases/$sha/openwrt/menu.sh ]] || exit 1
cat > "$stage/launcher" <<'EOF'
#!/bin/bash
# sbshell release launcher
set -eu
sha=$(cat /etc/sbshell/current)
[[ $sha =~ ^[0-9a-f]{40}$ ]] || exit 1
exec bash "/etc/sbshell/releases/$sha/openwrt/menu.sh" "$@"
EOF
if [[ -L /usr/bin/sbshell ]] || { [[ -e /usr/bin/sbshell ]] && ! grep -Fxq '# sbshell release launcher' /usr/bin/sbshell; }; then
    echo '已有其他 /usr/bin/sbshell，取消安装'; exit 1
fi
launcher=$(mktemp /usr/bin/.sbshell.XXXXXX)
cp "$stage/launcher" "$launcher"
chmod 700 "$launcher"
mv -f "$launcher" /usr/bin/sbshell
if [[ -s $root/current && $(cat "$root/current") != "$sha" ]]; then
    cp "$root/current" "$stage/previous"
    mv -f "$stage/previous" "$root/previous"
fi
echo "$sha" > "$stage/current"
mv -f "$stage/current" "$root/current"
if [[ ! -e /usr/bin/sb && ! -L /usr/bin/sb ]]; then
    ln -s sbshell /usr/bin/sb || echo '请直接运行 /usr/bin/sbshell'
elif [[ ! -L /usr/bin/sb ]]; then
    echo '保留已有 sb，运行 /usr/bin/sbshell 在“12 更新管理脚本”中迁移旧入口'
fi
echo "已切换到 $sha，请重新运行 sbshell。未改动内核、服务和配置。"
if [[ -e /etc/sing-box/scripts/menu.sh ]]; then
    echo '发现旧脚本，请检查旧 sb 别名及 cron，菜单中可迁移订阅任务。'
fi
