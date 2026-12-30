# Sbshell

OpenWrt 版本面向使用 procd、nftables 和 sing-box 1.14.x 的路由器。设计基线为 GL.iNet GL-BE3600、固件 4.10.3、手动安装的 sing-box 1.14.12。尚未在这些设备上实测。请遵守所在地法规及原项目关于分发的要求，禁止搬运到中国大陆。

**已有可用服务时，先备份，再决定是否交给脚本管理。** 安装脚本不会自动升级内核、替换配置、启停服务或修改 DNS 和防火墙。涉及网络切换时请保留独立管理连接，避免通过唯一的远程办公隧道操作。

## OpenWrt 安装

需要 root、Bash、curl、CA 根证书、jq 1.6+、sha1sum、sha256sum、cmp、mktemp、od、tar 和常用 BusyBox 工具。网络管理需要 nft、ip 和 procd。TUN 需要可用的 /dev/net/tun，TProxy 需要内核支持 nft_tproxy 和策略路由。内核模块请使用与固件匹配的软件源。脚本不自动安装依赖或更换软件源。

在 GitHub 打开要安装的版本，复制完整的 40 位提交 SHA。先把入口下载到临时目录，阅读后再执行。**分支未合并时请使用分支的提交 SHA**，直接选 main 可能仍是旧版。

```sh
REV='替换为完整提交SHA'
curl -q -fsSL --proto '=https' "https://raw.githubusercontent.com/gwd0715/sbshell/$REV/sbshall.sh" -o /tmp/sbshall.sh
# 确认下载成功并核对内容后
bash /tmp/sbshall.sh "$REV"
sbshell
```

安装器按同一提交的 Git 树下载 OpenWrt 目录和入口，逐个核对 Git blob，再原子切换 /etc/sbshell/current。GitHub 和本地信任的入口是信任来源，文件校验不等于独立签名。更新失败不会先删除上一版。菜单 12 的第二项可输入指定 SHA、main 或 previous。旧版本目录保留在 /etc/sbshell/releases，在菜单内更新成功后会重新进入当前版本。已有 sb 命令、别名和 /etc/sing-box/scripts 保持原样，优先用 /usr/bin/sbshell。旧版脚本不会自动停用，尤其需要核对原 cron。

## SBShell v2.0 中文菜单

在路由器上运行 `sbshell` 或 `sb`，也可以从电脑运行 `ssh -t root@路由器地址 /usr/bin/sbshell`。运行摘要和操作区由两行短虚线分隔。命令按功能分组，输入方括号内的数字即可操作。终端宽度达到 68 列时显示两列命令，窄屏显示单列，状态摘要按可用宽度换行。支持 ANSI 的交互终端以青蓝色显示分组标题和输入提示，绿色表示正常，红色标记停止或卸载，黄色提醒，灰色为辅助信息。非交互输出、未知终端类型或设置了 `NO_COLOR` 时使用无色文本。输入 0 退出或返回，空回车刷新，操作完成后按回车返回状态面板。

面板读取机型、系统、Linux 版本、sing-box 版本、procd、配置和本机定时任务。系统内存是总量减去可用量，进程内存来自 RSS。开机时长来自 /proc/uptime，进程时长通过启动时钟和系统空闲时钟估算。模式仅标记“配置”时，未确认对应接口或规则。定时更新显示计划时间，不代表上一次执行成功。缺少数据时显示未知。主页不联网，菜单 11 或 12 的第一项会查询官方稳定版和 feat/openwrt-safe-114 分支，在当前会话中显示最近一次查询结果。

| 分组 | 编号 | 操作 |
| --- | --- | --- |
| 服务管理 | 1 / 2 / 3 / 4 | 启动、停止、重启、切换开机自启。停止和重启需要确认 |
| 配置与网络 | 5 | 设置来源、预览、应用订阅、定时更新、默认参数 |
| | 6 | 检查配置、导入并重建本机配置，后者暂停原自动订阅 |
| | 7 / 8 | 查看或切换办公分流、管理 DNS 和 IPv6 |
| | 9 / 10 | 按模板切换代理模式、管理 TProxy 配套服务、查看面板访问设置和更换面板 |
| 更新与维护 | 11 / 12 | 检查、升级或回退内核和脚本 |
| | 13 / 14 | 网络诊断、最近 30 条系统日志摘要或警告和错误。仅显示时间、推断级别及类型 |
| | 15 / 16 | 备份与恢复、核对或创建 procd、管理 TProxy 及查看托管状态 |
| | 88 | 输入 YES 卸载工具入口及版本，保留内核、主服务、网络、配置、管理记录和备份。需先取消本工具的定时更新并停用 TProxy 配套服务 |

原有非交互参数 `cron`、`preview`、`apply`、`current`、`network`、`office`、`setup`、`clean`、`watch` 和 `diagnostics` 继续有效，不显示交互面板。

### 第一次使用

**已部署 1.14.12** 可按 13 → 15 → 16 依次诊断、备份和确认服务。核对 /etc/init.d/sing-box 使用 /usr/bin/sing-box run -c /etc/sing-box/config.json，支持 running，并以 root 读取私有配置。确认后仅记录服务脚本摘要，内容变化需要再次确认。使用其他配置路径、目录合并、非 root 用户或旧版 TProxy 钩子时，请先自行核对，避免接管。只想保留现有配置时无需导入或更新订阅。全新安装可按 16 → 11 → 5 → 1 → 4 操作。

内核更新从 [官方稳定版](https://github.com/SagerNet/sing-box/releases/latest) 查询资产，限定 1.14.x，核对架构、可用空间、大小、SHA-256、候选版本和现有配置。支持 arm64、amd64、386、armv6、armv7、riscv64 常见 Linux 构建。检测到系统包、架构不明、最新版本跨系列或无法校验时停止。旧版配置若无法通过候选内核校验，请先离线迁移。上一版保存在 /usr/bin/.sbshell-previous，回退也需要通过当前配置校验。

## 配置与订阅

- 使用 [TUN 模板](config_template/config_tun_1.14.json) 或 [TProxy 模板](config_template/config_tproxy_1.14.json)。将相应文件的固定提交 Raw 地址交给可信后端，后端需要展开 `{all}` 与 `filter`。模板不能直接当成完整配置。旧版模板仅供迁移参考，请勿直接部署。
- 菜单 5 设置来源时隐藏输入，留空沿用，输入 `-` 清空。使用完整 HTTPS 配置地址时清空后端和订阅。后端模式沿用 `后端/config/订阅&file=模板` 约定，订阅字符串需按后端约定编码，后端能够读到它。只信任能提供完整配置的来源，校验语法不能保证配置行为安全。
- 首次确认前可查看候选概况并取消。已有 manual.conf 可运行 `sbshell preview`，预览不会更换当前配置或重启。正式应用会**整份替换** config.json。上游副本保存在 upstream.json。本仓库的旧 config_tun、mt3600_config_tun、config_tproxy 经识别后转换旧 DNS、默认解析器和 HTTP 客户端，第三方旧格式请参照[官方迁移指南](https://github.com/SagerNet/sing-box/blob/v1.14.12/docs/migration.md)自行转换。
- 在 /etc/sing-box 中按需保留 private.conf（包含 group 和单个 outbound 的 JSON 对象）与 local.jq（输出单个对象）。两者在路由器本机合并，后续再应用网络策略、办公规则和面板限制。local.jq 应可重复应用。手工修改 config.json 后，定时、网络和办公更新会暂停，以免覆盖。核对后重新导入或手动应用订阅。请勿提交任何配置、密钥或备份。
- 菜单 5 的定时更新项确认后移除旧版生成的订阅和 UI 定时行，保留其他任务。新任务每天按本地时区执行，不自动切换代理模式。更改订阅来源文件后需再次手动应用。面板更新只支持人工触发。

## 网络选择

**TUN** 使用原生 auto_route、auto_redirect 与 fw4，保留固件防火墙。默认模板移除高端口统一直连规则。新模板和经过旧模板转换的配置默认使用 IPv4，端口 53 直连。第三方或导入的新版配置保留原有网络行为，菜单 8 才主动改写。网络策略以本仓库的出站标签及默认解析器为基础。

- `router` 保留路由器 DNS，TUN 的 dns_mode 为 disabled。适合已有 dnsmasq、本地域名、GL DNS 覆盖、AdGuard Home 或 VPN DNS 的环境。
- `hijack` 让 sing-box 接管匹配的 53 端口流量。先核对 [GL.iNet 4.10 DNS](https://docs.gl-inet.com/router/en/4/interface_guide/dns/) 和 VPN 策略，避免多方同时接管。路由器发往自身地址的查询、客户端加密 DNS 不一定走此路径。脚本不改 UCI、DHCP、RA 或系统 DNS。
- `ipv4` 仅在 sing-box DNS 内抑制 AAAA，不会关闭系统 IPv6。原生 IPv6、其他解析器和直连流量仍可能绕过。需要覆盖 IPv6 时选 TUN 的 `dual`，使用 fdfe:dcba:9876::1/126 并添加两条 IPv6 半默认路由，请核对地址冲突、上游连通性和防火墙。详见[官方 TUN 文档](https://github.com/SagerNet/sing-box/blob/v1.14.12/docs/configuration/inbound/tun.md)。
- **TProxy** 先用菜单 9 指定可信 LAN 设备并启用独立 /etc/init.d/sbshell-tproxy，再选 IPv4 模板。监听 7895，守护服务根据 procd 与 TCP/UDP 端口状态维护 inet sbshell_tp、标记 0x5342、策略优先级和路由表 10990。仅处理该 LAN 未打标的 IPv4，路由器本机、IPv6、保留网段及已有标记的流量不作通用代理。检查 GL 多 WAN、VPN、网络加速及现有策略标记。冲突时不要清空 fw4。停止主服务或转回 TUN 后可用菜单 9 禁用守护服务。脚本升级后运行中的守护服务沿用原版本直到重启。
- 旧版遗留的 /etc/nftables.conf、表 100 和规则由原管理方核对和清理。此版本不删除其他表，不写全局规则快照。

## 可选办公分流

默认关闭。将以下示例替换为实际获准使用的域名、网段、出站和 DNS 标签，保存在路由器 /etc/sing-box/office.local.json，权限 600。菜单 7 启用时读取本地副本，再次选择可关闭。修改源文件后关闭再启用。ip_cidr 可省略。

```json
{
  "domain_suffix": ["office.example"],
  "ip_cidr": ["192.0.2.0/24"],
  "outbound": "➡️ 直连",
  "dns_server": "dns_direct"
}
```

规则在通用分流前生效，仅影响进入 sing-box 的流量。内网域名应指定已有的企业 DNS 标签，避免发往公共解析器。使用 router 时还需在本机 DNS 端维护内网解析。既有排除网段和私网直连不会被该功能强制送入隧道。

## 面板与恢复

托管配置将启用的 Clash API 固定到 127.0.0.1:9095，每台路由器生成独立 panel.secret，mixed、HTTP 和 SOCKS 入站也限制到回环。通过 `ssh -L 9095:127.0.0.1:9095 root@路由器地址` 转发后访问本机 /ui/，密钥只在本机查看。面板使用第三方静态资源，请确认来源可信。菜单 10 更新面板需要 unzip。

运行中的服务仅在候选校验通过后重启，默认检查 procd 运行状态和相应防火墙表。可自行提供仅 root 可写的 /etc/sbshell/healthcheck，在 20 秒内以退出码 0 表示本地 DNS 和关键业务可用。未提供时无法证明端到端可用。原本停止的服务保持停止，首次启动由菜单 1 完成。

配置提交前保留最近三个自动快照，手动备份单独保留。菜单 15 恢复配置、订阅、私有节点、策略、密钥和本机过滤器，procd 与办公源文件副本仅供参考。备份不包含内核、UI、缓存、系统 DNS 或防火墙。配置文件逐个原子替换，遇到错误会尝试恢复，断电或强制终止不保证多文件一致。请保留设备外加密备份，回退失败时从独立管理连接检查快照和 /etc/sing-box/.sbshell.*。若锁残留，确认没有更新进程后再处理 /var/run/sbshell.lock。

## Debian、Ubuntu 和 Armbian

仍由 [原 Debian 菜单](debian/menu.sh) 管理。OpenWrt 的事务更新、服务保护和恢复流程不适用于该目录。
