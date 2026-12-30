#!/bin/bash
# 默认只访问本地，远端查询由用户触发，仅缓存到当前菜单进程。
core_remote= script_remote= checked=no
check_updates() {
    local url=https://api.github.com/repos
    local -a get=(curl -q -fsSL --proto '=https' --connect-timeout 4 --max-time 10)
    echo '正在查询官方稳定版及 feat/openwrt-safe-114 分支…'
    core_remote=$("${get[@]}" "$url/SagerNet/sing-box/releases/latest" 2>/dev/null |
        jq -er 'select(.draft==false and .prerelease==false) | .tag_name' 2>/dev/null)
    script_remote=$("${get[@]}" "$url/gwd0715/sbshell/branches/feat%2Fopenwrt-safe-114" 2>/dev/null |
        jq -er '.commit.sha' 2>/dev/null)
    [[ $core_remote =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || core_remote=
    [[ $script_remote =~ ^[0-9a-f]{40}$ ]] || script_remote=
    checked=yes
    printf '官方稳定版  %s\n分支提交    %s\n' "${core_remote:-未知}" "${script_remote:-未知}"
}
# 读取机型和系统版本时禁止终端控制序列。
platform() {
    local LC_ALL=C gl= release=
    device=未知
    if [[ -r /tmp/sysinfo/model ]]; then
        # 精简版 BusyBox tr 可能未编入字符类支持，用 Bash 自身校验。
        device=$(< /tmp/sysinfo/model)
        [[ $device != *[![:print:]]* ]] || device=未知
        if [[ $device =~ ^GL\.iNet[[:space:]]+(GL-)?([A-Za-z0-9-]+), ]]; then
            device=GL-${BASH_REMATCH[2]}
        fi
    fi
    arch=$(uname -m 2>/dev/null)
    linux=$(uname -r 2>/dev/null)
    if [[ -r /etc/glversion ]]; then
        gl=$(< /etc/glversion)
        [[ $gl =~ ^[0-9][a-zA-Z0-9._-]*$ ]] || gl=
    fi
    if [[ -r /etc/openwrt_release ]]; then
        release=$(sed -n "s/^DISTRIB_RELEASE=['\"]\{0,1\}\([a-zA-Z0-9._-]*\).*/\1/p" /etc/openwrt_release)
    fi
    os="OpenWrt ${release:-未知}"
    if grep -qi '^DISTRIB_ID=.*ImmortalWrt' /etc/openwrt_release 2>/dev/null; then
        os="ImmortalWrt ${release:-未知}"
        if [[ $device == 'QEMU Standard PC'* && $arch == x86_64 ]]; then device='ImmortalWrt x86_64'; fi
    fi
    if [[ -n $gl ]]; then os="OpenWrt / GL $gl"; fi
}
read_service() {
    local info rc
    pid=
    service=未知; service_color=$yellow; boot=未知; boot_color=$yellow
    rss=未知; elapsed=未知
    if [[ ! -e $INIT ]]; then service=未安装服务; return; fi
    [[ -x $INIT ]] || return
    "$INIT" enabled >/dev/null 2>&1
    rc=$?
    case $rc in
        0) boot=已开启; boot_color=$green ;;
        1) boot=未开启; boot_color=$gray ;;
    esac
    info=$(ubus call service list '{"name":"sing-box"}' 2>/dev/null |
        jq -er 'if type!="object" then empty elif .["sing-box"]==null then "off"
          else [.["sing-box"].instances[]? | select(.running==true)] |
            if length==0 then "off" elif length==1 then (.[0].pid // "on") else "on" end end' 2>/dev/null)
    if [[ $info == on || $info =~ ^[1-9][0-9]*$ ]] || { [[ -z $info ]] && running; }; then
        service=运行中; service_color=$green
        if [[ $info =~ ^[1-9][0-9]*$ ]]; then pid=$info; fi
    elif [[ $info == off ]]; then
        service=已停止; service_color=$red
        rss=未运行; elapsed=未运行
    fi
    [[ -n $pid && -r /proc/$pid/status ]] || return
    rss=$(awk '$1=="VmRSS:" {printf "%.1f MiB",$2/1024}' "/proc/$pid/status" 2>/dev/null)
    # 以 /proc/stat 的累计空闲时钟与 /proc/uptime 的空闲秒数可换算 USER_HZ。
    elapsed=$(awk '
        FILENAME=="/proc/stat" && $1=="cpu" {idle=$5; next}
        FILENAME=="/proc/uptime" {now=$1; if ($2>1) hz=int(idle/$2+0.5); next}
        FILENAME ~ /\/[0-9]+\/stat$/ && NF>=22 && hz>0 && $22>0 && now>=$22/hz {
            t=int(now-$22/hz); printf "%dd %02d:%02d:%02d",int(t/86400),int(t/3600)%24,int(t/60)%60,t%60
        }' /proc/stat /proc/uptime "/proc/$pid/stat" 2>/dev/null)
}
read_schedule() {
    local list
    schedule=未知
    command -v crontab >/dev/null || return
    if list=$(crontab -l 2>/dev/null); then
        if [[ $list =~ (^|$'\n')0[[:blank:]]+([0-9]+)[[:blank:]]+\*[[:blank:]]+\*[[:blank:]]+\*[[:blank:]]+/usr/bin/sbshell[[:blank:]]+cron ]]; then
            schedule="每天 ${BASH_REMATCH[2]}:00"
        elif [[ $list == *'/etc/sing-box/update-singbox.sh'* ]]; then
            schedule=旧任务待核对
        else schedule=未设置; fi
    elif [[ -d /etc/crontabs && ! -e /etc/crontabs/root ]]; then schedule=未设置; fi
}
read_updates() {
    local sha=
    [[ ! -r $ROOT/current ]] || read -r sha < "$ROOT/current"
    build=未知
    if [[ $sha =~ ^[0-9a-f]{40}$ ]]; then build=${sha:0:8}; fi
    core_update=未检查; script_update=未检查
    core_color=$gray; script_color=$gray
    if [[ $checked == yes ]]; then
        core_update=未知; script_update=未知
        core_color=$yellow; script_color=$yellow
        if [[ -n $core_remote && -n $version ]]; then
            if [[ $core_remote == "v$version" ]]; then core_update=与稳定版一致; core_color=$green
            else core_update="稳定版 $core_remote"; fi
        fi
        if [[ -n $script_remote && $build != 未知 ]]; then
            if [[ $script_remote == "$sha" ]]; then script_update=与分支一致; script_color=$green
            else script_update=分支版本不同; fi
        fi
    fi
}
read_overview() {
    local pid
    platform
    read_service
    mode=$(mode_of "$CONF/config.json" 2>/dev/null)
    if [[ $mode == TUN && -n $pid ]] && grep -qs '^iff:' /proc/"$pid"/fdinfo/*; then
        mode=TUN
    elif [[ $mode == TProxy && -n $pid ]] && nft list chain inet sbshell_tp lan >/dev/null 2>&1; then
        mode=TProxy
    elif [[ -n $mode ]]; then
        mode="$mode (配置)"
    else
        mode=模式未知
    fi
    version=$("$BIN" version 2>/dev/null | awk 'NR==1 && $1=="sing-box" && $2=="version" && $3~/^[0-9a-zA-Z._+-]+$/ {print $3}')
}

dashboard() {
    local memory uptime
    read_overview
    read_schedule
    read_updates
    memory=$(awk '/^MemTotal:/ {total=$2} /^MemAvailable:/ {avail=$2; seen=1}
        END {if (total>0 && seen && avail<=total) printf "%d/%d MiB", (total-avail)/1024,total/1024}' /proc/meminfo 2>/dev/null)
    uptime=$(awk '$1>0 {printf "%dd %02d:%02d:%02d",int($1/86400),int($1/3600)%24,int($1/60)%60,int($1)%60}' /proc/uptime 2>/dev/null)
    summary_line "SBShell v3.0" "$purple" "提交 $build" "$gray"
    summary_line "${device:-未知}" "" "$os" "" "Linux ${linux:-未知} (${arch:-未知})" "$gray"
    summary_line "sing-box ${version:-未知}" "" "$service" "$service_color" \
        "${mode:-模式未知}" "" "自启 $boot" "$boot_color"
    summary_line "内核归属 $(core_owner)" "$gray" "管理入口 /usr/bin/sbshell" "$gray"
    summary_line "系统内存 ${memory:-未知}" "" "进程内存 ${rss:-未知}" ""
    summary_line "开机时长 ${uptime:-未知}" "" "运行时长 ${elapsed:-未知}" ""
    summary_line "内核更新 $core_update" "$core_color" "脚本更新 $script_update" "$script_color" \
        "定时更新 $schedule" "$gray"
}
