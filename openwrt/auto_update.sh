#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
[[ -x /etc/init.d/cron ]] || fail '未安装 cron'
if [[ -f /etc/crontabs/root ]]; then
    crontab -l > "$scratch/old"
else
    : > "$scratch/old"
fi
# 只替换旧版软件生成的任务和带本项目标识的任务。
awk '!/^[0-9*\/ ,\t-]+\/etc\/sing-box\/update-(singbox|ui)\.sh[[:space:]]*$/ && !/ # sbshell-subscription$/' \
    "$scratch/old" > "$scratch/new"
read -rp '每天整点更新，输入小时 0–23，off 取消。将移除旧订阅及旧 UI 定时任务 > ' hour
if [[ $hour != off ]]; then
    [[ $hour =~ ^([0-9]|1[0-9]|2[0-3])$ ]] || fail '无效时间'
    adopted
    [[ -s subscription.sha256 && -s upstream.json && -s manual.conf && -s panel.secret ]] || fail '请先手动更新订阅'
    echo "0 $hour * * * /usr/bin/sbshell cron >/dev/null 2>&1 || logger -t sbshell 订阅更新失败 # sbshell-subscription" >> "$scratch/new"
fi
confirm '确认更新 root 定时任务？'
crontab "$scratch/new"
if ! /etc/init.d/cron restart; then
    crontab "$scratch/old"
    fail 'cron 重启失败，已恢复原任务'
fi
/etc/init.d/cron enabled || echo '注意，cron 尚未设置开机自启'
