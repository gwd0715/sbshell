#!/bin/bash

# 定义颜色
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m' # 无颜色

set -e
cat > /etc/sing-box/update-singbox.sh <<'EOF'
#!/bin/bash
exec bash /etc/sing-box/scripts/apply_subscription.sh
EOF
chmod 700 /etc/sing-box/update-singbox.sh

while true; do
    echo -e "${CYAN}请选择操作:${NC}"
    echo "1. 设置自动更新间隔"
    echo "2. 取消自动更新"
    read -rp "请输入选项 (1或2, 默认为1): " menu_choice
    menu_choice=${menu_choice:-1}

    if [[ "$menu_choice" == "1" ]]; then
        while true; do
            read -rp "请输入更新间隔小时数 (1-23小时,默认为12小时): " interval_choice
            interval_choice=${interval_choice:-12}

            if [[ "$interval_choice" =~ ^[1-9]$|^1[0-9]$|^2[0-3]$ ]]; then
                break
            else
                echo -e "${RED}输入无效,请输入1到23之间的小时数。${NC}"
            fi
        done

        
        if crontab -l 2>/dev/null | grep -q '/etc/sing-box/update-singbox.sh'; then
            echo -e "${RED}检测到已有自动更新任务。${NC}"
            read -rp "是否重新设置自动更新任务？(y/n): " confirm_reset
            if [[ "$confirm_reset" =~ ^[Yy]$ ]]; then
                crontab -l 2>/dev/null | grep -v '/etc/sing-box/update-singbox.sh' | crontab -
                echo "已删除旧的自动更新任务。"
            else
                echo -e "${CYAN}保持已有的自动更新任务。返回菜单。${NC}"
                exit 0
            fi
        fi

        
        (crontab -l 2>/dev/null; echo "0 */$interval_choice * * * /etc/sing-box/update-singbox.sh") | crontab -
        /etc/init.d/cron restart

        echo "定时更新任务已设置，每 $interval_choice 小时执行一次"
        break

    elif [[ "$menu_choice" == "2" ]]; then
        # 取消自动更新任务
        if crontab -l 2>/dev/null | grep -q '/etc/sing-box/update-singbox.sh'; then
            crontab -l 2>/dev/null | grep -v '/etc/sing-box/update-singbox.sh' | crontab -
            /etc.init.d/cron restart
            echo -e "${CYAN}自动更新任务已取消。${NC}"
        else
            echo -e "${CYAN}没有找到自动更新任务。${NC}"
        fi
        break

    else
        echo -e "${RED}输入无效, 请输入1或2。${NC}"
    fi
done
