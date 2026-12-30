#!/bin/bash
set -eu
cd "$(dirname "$0")"
case ${1:-menu} in
    cron|preview|apply|current|network|office|setup) exec bash apply_subscription.sh "$1" ;;
    clean) exec bash clean_nft.sh ;;
    watch) exec bash firewall.sh watch ;;
    diagnostics) exec bash check_environment.sh ;;
    menu) ;;
    *) echo '未知命令'; exit 1 ;;
esac
while :; do
    cat <<'EOF'

Sbshell · OpenWrt · sing-box 1.14
 1 诊断               2 确认/创建 procd      3 安装/升级稳定版
 4 内核回退           5 备份配置             6 恢复配置
 7 导入当前配置       8 设置订阅/切换模式    9 预览订阅
10 应用订阅          11 自动更新订阅        12 订阅默认参数
13 DNS / IPv6        14 办公分流            15 TProxy 配套服务
16 启动              17 停止                18 切换开机自启
19 面板更新          20 脚本升级/回退       21 检查当前配置
 0 退出
EOF
    read -rp '选择 > ' choice
    case $choice in
        1) cmd=(check_environment.sh) ;;
        2) cmd=(service.sh adopt) ;;
        3) cmd=(install_singbox.sh upgrade) ;;
        4) cmd=(install_singbox.sh rollback) ;;
        5) cmd=(backup.sh save) ;;
        6) cmd=(backup.sh restore) ;;
        7) cmd=(apply_subscription.sh current) ;;
        8) cmd=(apply_subscription.sh setup) ;;
        9) cmd=(apply_subscription.sh preview) ;;
        10) cmd=(apply_subscription.sh apply) ;;
        11) cmd=(auto_update.sh) ;;
        12) cmd=(set_defaults.sh) ;;
        13) cmd=(apply_subscription.sh network) ;;
        14) cmd=(apply_subscription.sh office) ;;
        15) cmd=(firewall.sh manage) ;;
        16) cmd=(service.sh start) ;;
        17) cmd=(service.sh stop) ;;
        18) cmd=(service.sh boot) ;;
        19) cmd=(update_ui.sh) ;;
        20) exec bash update_scripts.sh ;;
        21) cmd=(check_config.sh) ;;
        0) exit 0 ;;
        *) continue ;;
    esac
    bash "${cmd[@]}" || echo '操作取消或未完成，请查看上方提示'
done
