#!/bin/bash
# 仅供交互菜单使用，不改变 cron、procd 或其他命令的输出。
shopt -s checkwinsize
cyan= purple= green= yellow= red= gray= reset= clear_screen=
interactive=0
if [[ -t 1 && -t 0 ]]; then
    interactive=1
    case ${TERM:-} in
        xterm*|screen*|tmux*|linux*|ansi*|vt100*|rxvt*|alacritty*|foot*|putty*)
            clear_screen=$'\033[2J\033[H'
            if [[ -z ${NO_COLOR+x} ]]; then
                cyan=$'\033[1;36m'; purple=$'\033[1;35m'; green=$'\033[1;32m'
                yellow=$'\033[33m'; red=$'\033[31m'; gray=$'\033[90m'; reset=$'\033[0m'
                if [[ $TERM == *256color* || $TERM == *direct* ]]; then
                    cyan=$'\033[1;38;5;51m'; purple=$'\033[1;38;5;141m'
                    green=$'\033[1;38;5;121m'; gray=$'\033[38;5;146m'
                fi
            fi ;;
    esac
fi

layout() {
    local size= cols
    if [[ -t 0 ]] && command -v stty >/dev/null; then size=$(stty size 2>/dev/null); fi
    rows=${size%% *}
    [[ $rows =~ ^[1-9][0-9]{1,3}$ ]] || rows=${LINES:-24}
    [[ $rows =~ ^[1-9][0-9]{1,3}$ ]] || rows=24
    cols=${size##* }
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=${COLUMNS:-40}
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=40
    (( cols < 20 )) && cols=20
    (( cols > 85 )) && cols=85
    width=$((cols - 3))
}
# 标题和摘要只含固定中文及已过滤的 ASCII。颜色单独输出，不参与计宽。
# 在 C locale 下按字节遍历，避免 OpenWrt 缺少 UTF-8 locale 时截断汉字。
fit_text() {
    local LC_ALL=C value=$1 limit=$2 i=0 bytes step
    used=0
    while (( i < ${#value} )); do
        case ${value:i:1} in
            [[:print:]]) bytes=1; step=1 ;;
            *) bytes=3; step=2 ;;
        esac
        (( used + step <= limit )) || break
        i=$((i + bytes))
        used=$((used + step))
    done
    fitted=${value:0:i}
}

# 同一行内按语义片段换行，保留状态文字及其对应数值。
summary_line() {
    local used fitted pos=0
    printf '  '
    while (( $# >= 2 )); do
        fit_text "$1" "$width"
        if (( pos > 0 )); then
            if (( pos + 4 + used <= width )); then
                printf '    '
                pos=$((pos + 4))
            else
                printf '\n  '
                pos=0
            fi
        fi
        printf '%s%s%s' "$2" "$fitted" "$reset"
        pos=$((pos + used))
        shift 2
    done
    printf '\n'
}

# 固定像素字分两段上色，避免按 UTF-8 字节截取块字符。
brand() {
    local i
    local -a sb=(
        ' ▄████▄ ██████▄'
        '██    ▀ ██   ██'
        ' ▀████▄ ██████▀'
        '▄    ██ ██   ██'
        '▀█████▀ ██████▀'
    )
    local -a shell=(
        ' ▄████▄ ██              ███  ███ '
        '██    ▀ ██               ██   ██ '
        ' ▀████▄ █████▄  ▄████▄   ██   ██ '
        '▄    ██ ██  ██ ██▄▄▄█▀   ██   ██ '
        '▀█████▀ ██  ██ ▀█████▀  ▄██▄ ▄██▄'
    )
    if (( width >= 72 && rows >= 23 )); then
        for i in 0 1 2 3 4; do
            printf '  %s%s %s%s' "$cyan" "${sb[i]}" "$purple" "${shell[i]}"
            if (( i == 4 )); then
                printf '   v3.0    %s● %s' "$service_color" "$service"
            fi
            printf '%s\n' "$reset"
        done
    else
        printf '  %sSB%sShell  v3.0%s' "$cyan" "$purple" "$reset"
        if (( width < 31 )); then printf '\n  '; else printf '    '; fi
        printf '%s● %s%s\n' "$service_color" "$service" "$reset"
    fi

    # 只对受控 ASCII 及中文字段计宽，模式含“配置”时不能误报已运行。
    local used fitted join='  /  ' gap=5
    if (( width < 48 )); then join=' / '; gap=3; fi
    fit_text "sing-box ${version:-未知}$join$mode" "$width"
    local suffix=$fitted room=$((width - used - gap))
    if (( room >= 9 && (room >= 18 || room >= ${#device}) )); then
        fit_text "${device:-未知}" "$room"
        printf '  %s%s%s%s%s\n' "$gray" "$fitted" "$join" "$suffix" "$reset"
    else
        summary_line "${device:-未知}" "$gray" "sing-box ${version:-未知}" "$gray" "$mode" "$gray"
    fi
}

draw_menu() {
    local i accent marker label hint divider tip=返回
    layout
    printf '%s' "$clear_screen"
    if [[ $page == main ]]; then
        brand
        tip=退出
    else
        summary_line 'SBShell v3.0' "$purple" "$title" "$cyan"
    fi
    printf -v divider '%*s' "$width" ''
    printf '  %s%s%s\n' "$cyan" "${divider// /=}" "$reset"
    for ((i=0; i<${#labels[@]}; i++)); do
        label=${labels[i]}
        hint=${hints[i]}
        marker=' '; accent=
        [[ ${actions[i]} == uninstall ]] && accent=$red
        if (( i == cursor )); then marker='❯'; accent=$green; fi
        if (( rows >= 23 || i == 0 )); then printf '\n'; fi
        printf '  %s%s%s  %s%d%s  %s%s%s\n' "$green" "$marker" "$reset" "$purple" "$((i+1))" "$reset" "$accent" "$label" "$reset"
        if [[ -n $hint ]]; then
            if (( width < 42 )); then hint=${short_hints[i]}; fi
            if (( width >= 24 && rows >= 17 )); then
                printf '        %s%s%s\n' "$gray" "$hint" "$reset"
            fi
        fi
    done
    if (( rows >= 24 )); then printf '\n'; fi
    if (( interactive && width >= 49 )); then
        printf '  %s↑ ↓ 选择    Enter 确认    1-%d 快捷进入    0 %s%s ' "$purple" "${#labels[@]}" "$tip" "$reset"
    elif (( interactive && width >= 31 )); then
        printf '  %s↑↓ 回车确认  1-%d 进入  0 %s%s ' "$purple" "${#labels[@]}" "$tip" "$reset"
    else
        printf '  %s1-%d 选择  0 %s%s > ' "$purple" "${#labels[@]}" "$tip" "$reset"
    fi
}

# Bash read 在每次按键后自行恢复终端。普通数字键直接跳转，0 只退一级。
choose() {
    local key prefix arrow count=${#labels[@]} refreshed=$SECONDS
    while :; do
        if [[ $page == main ]] && (( SECONDS - refreshed >= 5 )); then
            read_overview
            refreshed=$SECONDS
        fi
        draw_menu
        if (( interactive )); then
            IFS= read -rsn1 key || exit 0
        else
            IFS= read -r key || exit 0
        fi
        case $key in
            $'\033')
                IFS= read -rsn1 -t 0.35 prefix || continue
                [[ $prefix == '[' || $prefix == O ]] || continue
                IFS= read -rsn1 -t 0.35 arrow || continue
                case $arrow in
                    A) cursor=$(((cursor+count-1)%count)) ;;
                    B) cursor=$(((cursor+1)%count)) ;;
                esac
                continue ;;
            0) selection=back ;;
            [1-9])
                (( key <= count )) || continue
                cursor=$((key-1))
                selection=${actions[cursor]} ;;
            ''|$'\r')
                (( interactive )) || continue
                selection=${actions[cursor]} ;;
            *) continue ;;
        esac
        printf '\n'
        return 0
    done
}
pause_menu() {
    printf '\n%s  回车返回%s ' "$gray" "$reset"
    IFS= read -r _ || exit 0
}
