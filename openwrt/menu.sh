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

# 每项绑定固定动作，冒号表示下一页。用户输入只用来选择索引。
item() {
    labels+=("$1")
    actions+=("$2")
    hints+=("${3:-}")
    short_hints+=("${4:-}")
}
load_page() {
    labels=(); actions=(); hints=(); short_hints=()
    case $page in
        main)
            read_overview
            item 服务管理 :service '启动 · 停止 · 重启 · 开机自启' '启停 · 重启 · 自启'
            item 配置与订阅 :config '订阅更新 · 配置文件 · 备份恢复' '订阅 · 配置 · 备份'
            item 网络与分流 :network '代理模式 · 分流规则 · DNS 与 IPv6' '模式 · 分流 · DNS'
            item 诊断与日志 :diagnostics '网络诊断 · 运行日志' '诊断 · 日志'
            item 系统维护 :system '内核升级 · 脚本更新 · 高级设置' '内核 · 脚本 · 高级' ;;
        service)
            item 启动 start
            item 停止 stop
            item 重启 restart
            item 切换开机自启 boot ;;
        config)
            item 订阅更新 :subscription
            item 配置文件 :files
            item 备份恢复 :backup ;;
        network)
            item 代理模式 :mode
            item 分流规则 :office
            item 'DNS 与 IPv6' :dns ;;
        diagnostics)
            item 网络诊断 diagnose
            item 运行日志 :logs
            item 详细运行状态 status
            item 检查当前配置 validate ;;
        system)
            item 内核升级 :core
            item 脚本更新 :scripts
            item 控制面板 :panel
            item 高级设置 :advanced ;;
        subscription)
            item 设置或更换来源 setup
            item 预览订阅 preview
            item 应用订阅 apply
            item 定时更新 schedule
            item 默认参数 defaults ;;
        files)
            item 检查当前配置 validate
            item 导入并重建当前配置 current ;;
        backup)
            item 创建手动备份 save
            item 恢复配置 restore ;;
        mode)
            item 通过模板切换模式 setup
            item '管理 TProxy 配套服务' firewall ;;
        office)
            item 查看办公分流 show_office
            item 切换办公分流 office ;;
        dns)
            item 查看网络策略 show_network
            item 设置解析与双栈 network ;;
        logs)
            item 最近日志摘要 logs
            item 仅错误和警告 warnings ;;
        core)
            item 检查更新 updates
            case $(core_owner) in
                手动|未安装)
                    item 安装或升级稳定版 upgrade
                    item 回退内核 rollback ;;
                *) item '包管理与内核归属' managed ;;
            esac ;;
        scripts)
            item 检查更新 updates
            item 指定提交或回退 scripts ;;
        panel)
            item 查看访问设置 show_panel
            item 安装或更新面板 panel ;;
        advanced)
            item '确认或创建 procd' adopt
            item '管理 TProxy 配套服务' firewall
            item 查看管理状态 managed
            item '迁移旧 sb 入口及权限' legacy
            item '还原旧 sb 入口' unlegacy
            item '卸载 SBShell' uninstall ;;
        *) exit 1 ;;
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
              else (if (.external_controller|startswith("127.0.0.1:") or startswith("[::1]:")) then "仅回环监听" else "非回环监听，请核对访问范围" end),
                (if (.secret//"")=="" then "未启用面板认证" else "已设置面板密钥" end) end' "$CONF/config.json" 2>/dev/null || return 1
            [[ -s $CONF/panel.secret ]] && echo '本机托管密钥文件 /etc/sing-box/panel.secret'
            echo '安装脚本不会自动修改现有面板的访问范围。'
            ;;
        managed)
            echo "sing-box 归属  $(core_owner)"
            if [[ -s $ROOT/legacy-current ]]; then echo '旧入口已备份，可恢复'; fi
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
    case $selection in
        start|stop|restart|boot|adopt) bash service.sh "$selection" ;;
        setup|preview|apply|current|office|network) bash apply_subscription.sh "$selection" ;;
        schedule) bash auto_update.sh ;;
        defaults) bash set_defaults.sh ;;
        validate) bash check_config.sh ;;
        save|restore) bash backup.sh "$selection" ;;
        show_office) detail office ;;
        show_network) detail network ;;
        show_panel) detail panel ;;
        managed) detail managed ;;
        legacy) bash legacy.sh take ;;
        unlegacy) bash legacy.sh restore ;;
        firewall) bash firewall.sh manage ;;
        panel) bash update_ui.sh ;;
        updates) check_updates ;;
        upgrade|rollback) bash install_singbox.sh "$selection" ;;
        scripts)
            bash update_scripts.sh || return 1
            if [[ -x /usr/bin/sbshell && -s $ROOT/current && $DIR != "$ROOT/releases/$(<"$ROOT/current")/openwrt" ]]; then
                pause_menu
                exec /usr/bin/sbshell
            fi ;;
        diagnose) bash check_environment.sh ;;
        status) dashboard ;;
        logs) bash logs.sh all ;;
        warnings) bash logs.sh warn ;;
        uninstall)
            printf '%s仅卸载管理工具，保留 sing-box、配置与备份。%s\n' "$red" "$reset"
            if bash uninstall.sh; then exit 0; else return 1; fi ;;
        *) return 1 ;;
    esac
}

page=main
title=
depth=0
cursor=0
while :; do
    load_page
    choose
    case $selection in
        back)
            (( depth > 0 )) || exit 0
            depth=$((depth-1))
            page=${parents[depth]}
            title=${titles[depth]}
            cursor=${positions[depth]} ;;
        :*)
            parents[depth]=$page
            titles[depth]=$title
            positions[depth]=$cursor
            depth=$((depth+1))
            page=${selection#:}
            title=${labels[cursor]}
            cursor=0 ;;
        *)
            execute || printf '%s操作取消或未完成，请核对提示。%s\n' "$yellow" "$reset"
            pause_menu ;;
    esac
done
