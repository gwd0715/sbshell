#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
[[ ! -e $ROOT/legacy-current ]] || fail '先选择“14 卸载 → 还原旧 sb 入口”，再卸载'
[[ -f /usr/bin/sbshell && ! -L /usr/bin/sbshell ]] &&
    grep -Fxq '# sbshell release launcher' /usr/bin/sbshell || fail '启动器来源不明，已取消'
[[ -d $ROOT/releases && ! -L $ROOT/releases && -s $ROOT/current ]] || fail '安装目录异常'
ref=$(cat "$ROOT/current")
[[ $ref =~ ^[a-f0-9]{40}$ && $DIR == "$ROOT/releases/$ref/openwrt" ]] || fail '请从当前版本启动卸载'
if [[ -f /etc/crontabs/root ]]; then
    [[ -r /etc/crontabs/root ]] || fail '无法确认 cron 状态'
    if grep -Eq '^[[:space:]]*[^#[:space:]].*/usr/bin/sbshell[[:space:]]+cron' /etc/crontabs/root; then
        fail '请先在订阅管理中关闭定时任务'
    fi
fi
if [[ -e /var/run/sbshell-tproxy.owner ]] ||
   { [[ -x $FW ]] && { "$FW" enabled || "$FW" running; }; }; then
    fail '请先在“4 配置文件管理 → 代理模式”中停用配套服务'
fi
confirm '卸载管理入口及已安装的脚本版本？保留内核、服务、网络、配置与备份。'
if [[ -L /usr/bin/sb && $(readlink /usr/bin/sb) == sbshell ]]; then rm /usr/bin/sb; fi
rm /usr/bin/sbshell
if [[ -f $FW && ! -L $FW ]] && cmp -s "$DIR/tproxy.init" "$FW"; then rm "$FW"; fi
rm -f "$ROOT/current" "$ROOT/previous"
for release in "$ROOT/releases/"*; do
    [[ ${release##*/} =~ ^[a-f0-9]{40}$ && ! -L $release && -f $release/openwrt/menu.sh && -f $release/sbshall.sh ]] || continue
    rm -rf "$release"
done
echo '已卸载 SBShell。保留 /etc/sbshell 下的管理数据与备份。'
