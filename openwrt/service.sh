#!/bin/bash
source "$(dirname "$0")/common.sh"
begin
stop_failed() { "$INIT" stop; }
case ${1:-} in
    adopt)
        if [[ ! -e $INIT && ! -L $INIT ]]; then
            confirm '未发现服务，创建最小 procd 服务（不启动、不启用）？'
            cp "$DIR/sing-box.init" "$work/service"
            chmod 755 "$work/service"
            mv "$work/service" "$INIT"
        else
            [[ -x $INIT ]] || fail '现有 init 文件不可执行，请手动核对'
            if grep -q 'configure_tproxy.sh' "$INIT"; then
                fail '旧版 procd 含防火墙钩子，需先自行解除冲突'
            fi
            check_instance
            echo "保留 $INIT，指纹 $(fingerprint)"
            confirm '请先核对 procd 使用 /usr/bin/sing-box run -c /etc/sing-box/config.json，支持 running，且无额外透明代理规则。确认授权管理？'
        fi
        fingerprint > "$work/service.sha256"
        mv "$work/service.sha256" "$ROOT/service.sha256"
        ;;
    start)
        adopted
        if running; then echo '已运行'; exit 0; fi
        check_config config.json
        preflight config.json
        undo=stop_failed
        "$INIT" start
        healthy || fail '服务启动失败'
        undo=
        ;;
    restart)
        adopted
        running || fail '服务未运行，请选择启动'
        check_config config.json
        preflight config.json
        confirm '重启 sing-box 将短暂中断代理，可能影响远程连接。'
        "$INIT" restart || fail 'procd 未能重启服务，请查看日志'
        healthy || fail '重启后服务未通过健康检查，请查看日志'
        ;;
    stop)
        adopted
        confirm '停止 sing-box 可能中断远程连接。'
        "$INIT" stop
        if [[ -x $FW ]]; then bash "$DIR/configure_tproxy.sh" down; fi
        ;;
    boot)
        adopted
        if "$INIT" enabled; then
            confirm '当前已启用，禁用开机自启但保留运行状态？'
            "$INIT" disable
            if "$INIT" enabled; then fail '禁用未生效'; fi
        else
            check_config config.json
            preflight config.json
            confirm '启用开机自启但不立即启动？'
            "$INIT" enable
            "$INIT" enabled || fail '启用未生效'
        fi
        ;;
    *) fail '未知服务操作' ;;
esac
echo '服务操作完成'
