#!/bin/bash
set -eu
cd "$(dirname "$0")"
# 保持非交互入口安静，尤其是由 cron、procd 调用的路径。
case ${1:-menu} in
    cron|preview|apply|current|network|office|setup) exec bash apply_subscription.sh "$1" ;;
    clean) exec bash clean_nft.sh ;;
    watch) exec bash firewall.sh watch ;;
    diagnostics) exec bash check_environment.sh ;;
    menu) ;;
    *) echo '未知命令'; exit 1 ;;
esac
source ./common.sh
# 状态读取失败不应退出菜单。写操作仍由独立的严格模式脚本执行。
set +e
source ./display.sh
source ./status.sh

main_page() {
    dashboard
    separator
    section '服务管理' first
    command_line 1 启动 "$green" 2 停止 "$red"
    command_line 3 重启 "$yellow" 4 开机自启 ""
    section '配置与网络'
    command_line 5 订阅管理 "" 6 配置管理 ""
    command_line 7 分流规则 "" 8 'DNS 与 IPv6' ""
    command_line 9 代理模式 "" 10 控制面板 ""
    section '更新与维护'
    command_line 11 内核管理 "" 12 脚本更新 ""
    command_line 13 网络诊断 "" 14 运行日志 ""
    command_line 15 备份恢复 "" 16 高级设置 ""
    if (( compact )); then
        printf '\n'
        command_line 0 退出 "$gray" 88 '卸载 SBShell' "$red"
    else
        command_line 88 '卸载 SBShell' "$red"
        printf '\n'
        command_line 0 退出 "$gray"
    fi
    prompt
}

# 选项仅从固定列表生成。用户输入按字符串匹配，不参与命令拼接。
submenu() {
    local title=$1 i=1
    shift
    heading '操作菜单'
    section "$title"
    while (( $# >= 2 )); do
        command_line "$i" "$1" "" "$((i+1))" "$2" ""
        i=$((i+2))
        shift 2
    done
    if (( $# )); then command_line "$i" "$1" ""; fi
    printf '\n'
    command_line 0 返回主菜单 "$gray"
    prompt
}

show_page() {
    case $page in
        main) main_page ;;
        5) submenu 订阅管理 设置或更换来源 预览订阅 应用订阅 定时更新 默认参数 ;;
        6) submenu 配置管理 检查当前配置 导入并重建当前配置 ;;
        7) submenu 分流规则 查看办公分流 切换办公分流 ;;
        8) submenu 'DNS 与 IPv6' 查看网络策略 设置解析与双栈 ;;
        9) submenu 代理模式 通过模板切换模式 '管理 TProxy 配套服务' ;;
        10) submenu 控制面板 查看访问设置 安装或更新面板 ;;
        11) submenu 内核管理 检查更新 安装或升级稳定版 回退内核 ;;
        12) submenu 脚本更新 检查更新 指定提交或回退 ;;
        13) submenu 网络诊断 系统及网络概况 配置校验 ;;
        14) submenu 运行日志 最近日志摘要 仅错误和警告 ;;
        15) submenu 备份恢复 创建手动备份 恢复配置 ;;
        16) submenu 高级设置 '确认或创建 procd' '管理 TProxy 配套服务' 查看管理状态 ;;
    esac
}

detail() {
    case $1 in
        office)
            [[ ! -s $CONF/office.local.json ]] && echo '本地办公源文件未设置'
            if [[ -s $CONF/office.json ]]; then
                echo '存在办公策略副本'
                jq -r '"域名后缀数  \(.domain_suffix|length)    网段数  \(.ip_cidr|length)"' "$CONF/office.json" 2>/dev/null || return 1
            else echo '未启用办公策略副本'; fi
            ;;
        network)
            jq -r '"DNS 服务器数  \(.dns.servers|length)",
                (.inbounds[]|select(.type=="tun")|
                "TUN DNS  \(.dns_mode // "未显式设置")",
                "自动路由  \(.auto_route // false)    自动重定向  \(.auto_redirect // false)",
                "IPv6 地址  \(if ([.address]|flatten|map(select(type=="string" and contains(":")))|length)>0 then "有" else "无" end)")' \
                "$CONF/config.json" 2>/dev/null || return 1
            echo 'IPv4 策略不会阻断系统 IPv6，请同时核对路由器 DNS。'
            ;;
        panel)
            jq -r '.experimental.clash_api |
              if (.external_controller // "")=="" then "控制面板未启用"
              else (if (.external_controller|test("^(127[.]0[.]0[.]1|\\[::1\\]):")) then "仅回环监听" else "非回环监听，请核对访问范围" end),
                (if (.secret//"")=="" then "未启用面板认证" else "已设置面板密钥" end) end' "$CONF/config.json" 2>/dev/null || return 1
            [[ -s $CONF/panel.secret ]] && echo '本机托管密钥文件 /etc/sing-box/panel.secret'
            echo '安装脚本不会自动修改现有面板的访问范围。'
            ;;
        managed)
            if [[ -s $ROOT/service.sha256 && $(fingerprint 2>/dev/null) == "$(<"$ROOT/service.sha256")" ]]; then
                echo 'procd 指纹匹配'
            else echo '请重新核对 procd'; fi
            if [[ -s $CONF/managed.sha256 && $(sha256sum "$CONF/config.json" 2>/dev/null | cut -d" " -f1) == "$(<"$CONF/managed.sha256")" ]]; then
                echo '配置与上次托管版本一致'
            else echo '配置未托管或已有外部修改'; fi
            ;;
    esac
}

execute() {
    case "$page/$choice" in
        main/1) bash service.sh start ;;
        main/2) bash service.sh stop ;;
        main/3) bash service.sh restart ;;
        main/4) bash service.sh boot ;;
        main/88)
            printf '%s仅卸载管理工具，保留 sing-box、配置与备份。%s\n' "$red" "$reset"
            if bash uninstall.sh; then exit 0; else return 1; fi ;;
        5/1|9/1) bash apply_subscription.sh setup ;;
        5/2) bash apply_subscription.sh preview ;;
        5/3) bash apply_subscription.sh apply ;;
        5/4) bash auto_update.sh ;;
        5/5) bash set_defaults.sh ;;
        6/1|13/2) bash check_config.sh ;;
        6/2) bash apply_subscription.sh current ;;
        7/1) detail office ;;
        7/2) bash apply_subscription.sh office ;;
        8/1) detail network ;;
        8/2) bash apply_subscription.sh network ;;
        9/2|16/2) bash firewall.sh manage ;;
        10/1) detail panel ;;
        10/2) bash update_ui.sh ;;
        11/1|12/1) check_updates ;;
        11/2) bash install_singbox.sh upgrade ;;
        11/3) bash install_singbox.sh rollback ;;
        12/2)
            bash update_scripts.sh || return 1
            if [[ -x /usr/bin/sbshell && -s $ROOT/current && $DIR != "$ROOT/releases/$(<"$ROOT/current")/openwrt" ]]; then
                pause_menu
                exec /usr/bin/sbshell
            fi ;;
        13/1) bash check_environment.sh ;;
        14/1) bash logs.sh all ;;
        14/2) bash logs.sh warn ;;
        15/1) bash backup.sh save ;;
        15/2) bash backup.sh restore ;;
        16/1) bash service.sh adopt ;;
        16/3) detail managed ;;
        *) printf '%s请选择列表中的编号。%s\n' "$yellow" "$reset" ;;
    esac
}

page=main
while :; do
    show_page
    if [[ $choice == 0 ]]; then
        [[ $page == main ]] && exit 0
        page=main
        continue
    fi
    if [[ $page == main && $choice =~ ^([5-9]|1[0-6])$ ]]; then
        page=$choice
        continue
    fi
    if [[ -z $choice ]]; then continue; fi
    execute || printf '%s操作取消或未完成，请核对提示。%s\n' "$yellow" "$reset"
    pause_menu
    page=main
done
