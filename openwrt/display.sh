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
    local size= cols
    if [[ -t 0 ]] && command -v stty >/dev/null; then size=$(stty size 2>/dev/null); fi
    cols=${size##* }
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=${COLUMNS:-40}
    [[ $cols =~ ^[1-9][0-9]{1,3}$ ]] || cols=40
    (( cols < 20 )) && cols=20
    (( cols > 89 )) && cols=89
    inner=$((cols - 5))
    left=$(((inner - 3) / 2))
    right=$((inner - 3 - left))
    printf -v rule '%*s' "$((inner + 2))" ''
    rule=${rule// /─}
    printf '%s' "$clear_screen"
}
border() { printf '%s%s%s%s%s\n' "$cyan" "$1" "$rule" "$2" "$reset"; }
cell() {
    # OpenWrt 经常只有 C locale。按 UTF-8 字节走，三字节中文占两个终端列。
    local LC_ALL=C value=$1 color=$2 width=$3 i=0 n=0 bytes step
    while (( i < ${#value} )); do
        case ${value:i:1} in
            [[:print:]]) bytes=1; step=1 ;;
            *) bytes=3; step=2 ;;
        esac
        (( n + step <= width )) || break
        i=$((i + bytes))
        n=$((n + step))
    done
    printf '%s%s%s%*s' "$color" "${value:0:i}" "$reset" "$((width - n))" ''
}
row() {
    printf '%s│%s ' "$cyan" "$reset"
    if (( $# == 4 && inner >= 63 )); then
        cell "$1" "$2" "$left"
        printf ' %s│%s ' "$cyan" "$reset"
        cell "$3" "$4" "$right"
    else
        cell "$1" "$2" "$inner"
    fi
    printf ' %s│%s\n' "$cyan" "$reset"
    if (( $# == 4 && inner < 63 )); then row "$3" "$4"; fi
}
section() {
    # 主菜单三组标题均为中文，嵌入分隔线以适应 24 行终端。
    local LC_ALL=C label=$1 line
    local remaining=$((inner - 1 - ${#label} / 3 * 2))
    printf -v line '%*s' "$remaining" ''
    printf '%s├─ %s%s %s%s┤%s\n' "$cyan" "$blue" "$label" "$cyan" "${line// /─}" "$reset"
}
heading() {
    layout
    border ┌ ┐
    row "SBShell v2.0  $1" "$blue"
}
prompt() {
    border └ ┘
    printf '%s选择%s > ' "$cyan" "$reset"
    IFS= read -r choice || exit 0
}
pause_menu() {
    printf '\n%s回车刷新%s ' "$gray" "$reset"
    IFS= read -r _ || exit 0
}
