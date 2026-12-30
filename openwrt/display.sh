#!/bin/bash
# 交互界面专用。状态值限于可打印 ASCII、固定中文和数值，颜色不参与计宽。
shopt -s checkwinsize
cyan= blue= green= yellow= red= gray= reset= clear_screen=
if [[ -t 1 && -t 0 && -z ${NO_COLOR+x} ]]; then
    case ${TERM:-} in
        xterm*|screen*|tmux*|linux*|ansi*|vt100*|rxvt*|alacritty*|foot*|putty*)
            cyan=$'\033[36m'; blue=$'\033[1;36m'; green=$'\033[32m'
            yellow=$'\033[33m'; red=$'\033[31m'; gray=$'\033[90m'
            reset=$'\033[0m'; clear_screen=$'\033[2J\033[H'
            if [[ $TERM == *256color* ]]; then
                cyan=$'\033[38;5;38m'; blue=$'\033[1;38;5;81m'
            fi ;;
    esac
fi

layout() {
    local size= cols rows
    if [[ -t 0 ]] && command -v stty >/dev/null; then size=$(stty size 2>/dev/null); fi
    rows=${size%% *}
    [[ $rows =~ ^[1-9][0-9]{1,3}$ ]] || rows=${LINES:-0}
    cols=${size##* }
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=${COLUMNS:-40}
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=40
    (( cols < 20 )) && cols=20
    wide=0
    (( cols >= 68 )) && wide=1
    compact=0
    if [[ $rows =~ ^[1-9][0-9]{1,3}$ ]] && (( wide && rows <= 25 )); then compact=1; fi
    # 预留左侧缩进和终端最后一列。大屏也保持紧凑的命令间距。
    (( cols > 67 )) && cols=67
    width=$((cols - 3))
    printf '%s' "$clear_screen"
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

separator() {
    local dashes='---' i
    for ((i=1; i<11 && i*6+3 <= width; i++)); do dashes+='   ---'; done
    (( compact )) || printf '\n'
    printf '  %s%s\n  %s%s\n' "$cyan" "$dashes" "$dashes" "$reset"
}

section() {
    if (( ! compact )) || [[ ${2:-} != first ]]; then printf '\n'; fi
    printf '  %s-- --%s  %s%s%s\n' "$cyan" "$reset" "$blue" "$1" "$reset"
}

# 参数为编号、命令、颜色。第一列按显示宽度填空格，末列不输出尾空格。
command_line() {
    local used fitted column=28
    printf '  '
    while (( $# >= 3 )); do
        printf '%s[%2d]%s  %s%s%s' "${3:-$cyan}" "$1" "$reset" "$3" "$2" "$reset"
        if (( $# > 3 )); then
            fit_text "$2" "$width"
            if (( wide && used + 8 <= column )); then
                printf '%*s' "$((column - used - 6))" ''
            else
                printf '\n  '
            fi
        fi
        shift 3
    done
    printf '\n'
}

heading() {
    layout
    (( compact )) || printf '\n'
    summary_line 'SBShell v2.0' "$blue" "$1" "$gray"
}
prompt() {
    (( compact )) || printf '\n'
    printf '%s  >>> 请输入编号%s  ' "$blue" "$reset"
    IFS= read -r choice || exit 0
}
pause_menu() {
    printf '\n%s  回车刷新%s ' "$gray" "$reset"
    IFS= read -r _ || exit 0
}
