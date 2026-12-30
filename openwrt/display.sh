#!/bin/bash
# 只在交互菜单启用颜色。所有标题与编号都按可见列数排版。
shopt -s checkwinsize
cyan= green= yellow= red= reset= clear_screen=
if [[ -t 1 && -t 0 ]]; then
    case ${TERM:-} in
        xterm*|screen*|tmux*|linux*|ansi*|vt100*|rxvt*|alacritty*|foot*|putty*)
            clear_screen=$'\033[2J\033[H'
            if [[ -z ${NO_COLOR+x} ]]; then
                cyan=$'\033[36m'; green=$'\033[32m'
                yellow=$'\033[33m'; red=$'\033[31m'; reset=$'\033[0m'
            fi ;;
    esac
fi

layout() {
    local size= cols
    if [[ -t 0 ]] && command -v stty >/dev/null; then size=$(stty size 2>/dev/null); fi
    cols=${size##* }
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=${COLUMNS:-40}
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=40
    width=$((cols < 40 ? cols : 40))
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
        fit_text "$1" "$((width-2))"
        if (( pos > 0 )); then
            if (( pos + 4 + used <= width - 2 )); then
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

rule() {
    local line
    printf -v line '%*s' "$width" ''
    printf '%s%s%s\n' "$cyan" "${line// /$1}" "$reset"
}

center() {
    local used fitted
    fit_text "$1" "$width"
    printf '%*s%s%s%s\n' "$(((width-used)/2))" '' "$cyan" "$fitted" "$reset"
}

field() {
    local used fitted value=$2
    # 字段名均为四个汉字，冒号和空格各一列。
    if (( width < 30 )); then
        if [[ $1 == 固件版本 && $value == 'ImmortalWrt '* ]]; then value=${value#* }; fi
        if [[ $value == 'QEMU Standard PC (Q35)' ]]; then value='QEMU Q35'; fi
    fi
    if (( width < 16 )); then
        printf '%s:\n' "$1"
        fit_text "$value" "$width"
    else
        printf ' %s: ' "$1"
        fit_text "$value" "$((width-11))"
        if [[ $value != "$fitted" ]]; then
            fit_text "$value" "$((width-14))"
            fitted+=...
        fi
    fi
    printf '%s%s%s\n' "${3:-}" "$fitted" "$reset"
}

option() {
    local number=$1 text=$2 action=$3 used fitted color=
    printf ' %s%2d%s. ' "$yellow" "$number" "$reset"
    case $action in
        stop|uninstall|:remove) color=$red ;;
        :service)
            if (( width >= 23 )); then
                printf '启动 / %s停止%s / 重启\n' "$red" "$reset"
                return
            fi ;;
    esac
    # 窄屏在完整字符后换行，续行与选项正文对齐。
    while :; do
        fit_text "$text" "$((width-5))"
        printf '%s%s%s\n' "$color" "$fitted" "$reset"
        [[ $text != "$fitted" ]] || break
        text=${text#"$fitted"}
        printf '     '
    done
}

draw_menu() {
    local i tip=返回
    layout
    printf '%s' "$clear_screen"
    rule =
    center 'SBShell 3.0'
    if [[ $page == main ]]; then
        center 'Sing-box 管理工具'
        rule =
        field 设备型号 "${device:-未知}"
        field 固件版本 "${firmware:-未知}"
        field 内核版本 "${version:-未知}"
        field 运行状态 "$service" "$service_color"
        field 代理模式 "$mode"
        field 开机启动 "$boot" "$boot_color"
        tip=退出
    else
        center "$title"
    fi
    rule =
    for ((i=0; i<${#labels[@]}; i++)); do
        option "$((i+1))" "${labels[i]}" "${actions[i]}"
    done
    rule -
    option 0 "$tip" back
    rule =
}

choose() {
    local key count=${#labels[@]}
    draw_menu
    while :; do
        printf '请输入选项 [0-%d]: ' "$count"
        IFS= read -r key || exit 0
        if [[ $key == 0 ]]; then
            selection=back
            return
        fi
        # 严格限制为十进制编号，避免将未校验的输入用作算术表达式。
        if [[ $key =~ ^[1-9][0-9]?$ ]] && (( key <= count )); then
            index=$((key-1))
            selection=${actions[index]}
            return
        fi
        printf '请输入 0 到 %d 之间的数字。\n' "$count"
    done
}
pause_menu() {
    printf '\n按回车返回 '
    IFS= read -r _ || exit 0
}
