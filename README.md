# SBShell 3.0

OpenWrt 版本面向使用 procd、nftables 和 sing-box 1.14.x 的路由器。适配 GL.iNet GL-BE3600 4.10.3 上手动安装的 sing-box 1.14.12，以及 ImmortalWrt 23.05.3 x86_64 上由 opkg 管理的 1.14.10。严禁将内核和订阅备份放入 Git。请遵守所在地法规及原项目关于分发的要求，禁止搬运到中国大陆。

**已有可用服务时，先备份，再决定是否交给脚本管理。** 安装脚本不会自动升级内核、替换配置、启停服务或修改 DNS 和防火墙。涉及网络切换时请保留独立管理连接，避免通过唯一的远程办公隧道操作。

## OpenWrt 安装

需要 root、Bash、curl、CA 根证书、jq 1.6+、sha256sum、cmp、mktemp、tar 和常用 BusyBox 工具。网络管理需要 nft、ip 和 procd。TUN 需要可用的 /dev/net/tun，TProxy 需要内核支持 nft_tproxy 和策略路由。内核模块请使用与固件匹配的软件源。默认仅检测缺失项。允许使用现有软件源补齐安装依赖时，用 `SBSHELL_INSTALL_DEPS=1 sh /tmp/sbshall.sh "$REV"`，安装器按需调用 opkg 或 apk，不修改软件源或自动安装内核模块。缺少 curl 时可从可信管理机传入入口。自定义健康检查另需 timeout。

精简固件缺少 sha1sum 时，安装器从对应 Git blob API 取得文件内容并与下载的脚本逐字节比对，会额外占用 GitHub API 配额。生成面板密钥不依赖 od。内置 jq 过滤器无需正则库，自定义 local.jq 仍需符合本机 jq 能力。缺少 stty 时从 Bash 读取终端宽度，无法确定时采用紧凑布局。

在 GitHub 打开要安装的版本，复制完整的 40 位提交 SHA。先把入口下载到临时目录，阅读后再执行。**分支未合并时请使用分支的提交 SHA**，直接选 main 可能仍是旧版。

```sh
REV='替换为完整提交SHA'
curl -q -fsSL --proto '=https' "https://raw.githubusercontent.com/gwd0715/sbshell/$REV/sbshall.sh" -o /tmp/sbshall.sh
# 确认下载成功并核对内容后
bash /tmp/sbshall.sh "$REV"
sbshell
```

安装器按同一提交的 Git 树下载 OpenWrt 目录和入口，逐个核对 Git blob，再原子切换 /etc/sbshell/current。GitHub 和本地信任的入口是信任来源，文件校验不等于独立签名。更新失败不会先删除上一版。在“系统维护 → 脚本更新 → 指定提交或回退”中可输入指定 SHA、main 或 previous。旧版本目录保留在 /etc/sbshell/releases，在菜单内更新成功后会重新进入当前版本。已有 sb 命令、别名和 /etc/sing-box/scripts 保持原样，优先用 /usr/bin/sbshell。旧版脚本不会自动停用，尤其需要核对原 cron。

### 旧版迁移与回退

- 只使用管理菜单时，无需接管原服务或重建配置。首次部署前另存仅 root 可读的设备备份，包含 /etc/sing-box、原服务脚本、/usr/bin/sb、登录文件及包管理记录。不要将备份上传 GitHub。
- 通过 `/usr/bin/sbshell` 进入“系统维护 → 高级设置 → 迁移旧 sb 入口及权限”。只接受旧项目标准启动脚本，保存入口及配置快照到 /etc/sbshell/backups，再切换 sb 链接并清除 /root/.bashrc 中精确匹配的旧别名。旧脚本目录、原订阅内容、私有规则和端口都保留。manual.conf、defaults.conf、private.conf、local.jq 和 mode.conf 若存在则收紧到 600。已有 Bash 会话请重新登录或执行 `unalias sb`。
- 选“还原旧 sb 入口”恢复旧入口及别名，保留收紧后的权限和新版 sbshell。登录文件有新改动时需手工合并。此操作不重启服务。卸载前先还原旧入口。配置恢复是另一项操作，可能重启服务。
- 可信管理机可用 `git archive --format=tar "$REV" sbshall.sh openwrt` 生成指定提交归档。通过已验证的 SSH 传输归档、同版入口及独立计算的归档 SHA-256，执行 `bash /tmp/sbshall.sh "$REV" --archive "$TAR" "$SHA256"`。离线模式信任管理机核对的提交与摘要，只用于自己从已知提交生成的归档。

## SBShell v3.0 中文菜单

在路由器上运行 `sbshell` 或 `sb`，也可以从电脑运行 `ssh -t root@路由器地址 /usr/bin/sbshell`。用 ↑ ↓ 移动薄荷绿箭头，按 Enter 确认。数字键直接进入对应选项，无需再按回车。按 0 返回上一级，在首页按 0 退出。操作完成后按回车返回当前菜单，返回上级时保留原选择。

首页显示设备型号、sing-box 版本、模式和服务状态。只有确认服务运行时才显示绿色圆点。模式带“配置”表示尚未确认对应的 TUN 接口或 TProxy 规则。缺少数据时显示未知。窄屏自动换成紧凑标题和短说明，设置 `NO_COLOR=1` 可关闭颜色。非交互输入按行读取数字。

| 编号 | 一级菜单 | 常用操作 |
| --- | --- | --- |
| 1 | 服务管理 | 启动、停止、重启、切换开机自启 |
| 2 | 配置与订阅 | 订阅更新、配置文件、备份恢复 |
| 3 | 网络与分流 | 代理模式、分流规则、DNS 与 IPv6 |
| 4 | 诊断与日志 | 网络诊断、运行日志、详细运行状态、检查当前配置 |
| 5 | 系统维护 | 内核升级、脚本更新、控制面板、高级设置 |

“诊断与日志 → 详细运行状态”显示架构、系统、内核、提交、开机自启、内存、时长和更新状态。系统内存是总量减去可用量，进程内存来自 RSS，进程时长按系统时钟估算。定时更新显示计划时间，不代表执行成功。运行日志提供最近 30 条摘要，仅显示时间、推断级别和类型。主页不联网，可在内核升级或脚本更新中选择“检查更新”，查询结果仅在本次会话中保留。

停止、重启及卸载均需确认。卸载入口为“系统维护 → 高级设置 → 卸载 SBShell”。需先取消本工具的定时任务并停用 TProxy 配套服务，再输入 YES。卸载保留内核、主服务、网络、配置、管理记录和备份。

原有非交互参数 `cron`、`preview`、`apply`、`current`、`network`、`office`、`setup`、`clean`、`watch` 和 `diagnostics` 继续有效，不显示交互面板。

### 第一次使用

**已有 1.14.x** 可先在“诊断与日志”中查看网络诊断，再到“配置与订阅 → 备份恢复”创建手动备份，最后在“系统维护 → 高级设置”确认 procd。核对 /etc/init.d/sing-box 使用 /usr/bin/sing-box run -c /etc/sing-box/config.json，支持 running，并以 root 读取私有配置。已有运行实例时核对 ubus 中的命令、权限与实例数。确认后仅记录服务脚本摘要，内容变化需要再次确认。使用其他配置路径、目录合并、非 root 用户或旧版 TProxy 钩子时，请先自行核对，避免接管。只想保留现有配置时无需导入或更新订阅。全新安装时先通过“系统维护”创建 procd 服务并安装内核，再设置订阅，最后在“服务管理”中启动并按需开启自启。

“详细运行状态”可查看内核归属。opkg 管理的内核按安装清单和包查询识别，apk 使用归属查询。包管理或归属未知时隐藏手动替换功能，直接调用升级或回退脚本也会拒绝覆盖。请继续通过原包管理器维护该内核。

手动安装的内核更新从 [官方稳定版](https://github.com/SagerNet/sing-box/releases/latest) 查询资产，限定 1.14.x，核对架构、可用空间、大小、SHA-256、候选版本和现有配置。支持 arm64、amd64、386、armv6、armv7、riscv64 常见 Linux 构建。检测到系统包、架构不明、最新版本跨系列或无法校验时停止。旧版配置若无法通过候选内核校验，请先离线迁移。上一版保存在 /usr/bin/.sbshell-previous，回退也需要通过当前配置校验。

## 配置与订阅

- 使用 [TUN 模板](config_template/config_tun_1.14.json) 或 [TProxy 模板](config_template/config_tproxy_1.14.json)。将相应文件的固定提交 Raw 地址交给可信后端，后端需要展开 `{all}` 与 `filter`。模板不能直接当成完整配置。旧版模板仅供迁移参考，请勿直接部署。
- “配置与订阅 → 订阅更新”设置来源时隐藏输入，留空沿用，输入 `-` 清空。使用完整 HTTPS 配置地址时清空后端和订阅。后端模式沿用 `后端/config/订阅&file=模板` 约定，订阅字符串需按后端约定编码，后端能够读到它。只信任能提供完整配置的来源，校验语法不能保证配置行为安全。
- 读取旧订阅时，仅为裸主机名或主机名加端口补上 HTTPS，不退回 HTTP。保留原文件内容。沿用旧默认值时按 mode.conf 选取 TUN_TEMPLATE_URL 或 TPROXY_TEMPLATE_URL。后端不支持 HTTPS 时请换用可信来源。
- 首次确认前可查看候选概况并取消。已有 manual.conf 可运行 `sbshell preview`，预览不会更换当前配置或重启。正式应用会**整份替换** config.json。上游副本保存在 upstream.json。本仓库的旧 config_tun、mt3600_config_tun、config_tproxy 经识别后转换旧 DNS、默认解析器和 HTTP 客户端，第三方旧格式请参照[官方迁移指南](https://github.com/SagerNet/sing-box/blob/v1.14.12/docs/migration.md)自行转换。
- 在 /etc/sing-box 中按需保留 private.conf（包含 group 和单个 outbound 的 JSON 对象）与 local.jq（输出单个对象）。两者在路由器本机合并，后续再应用网络策略、办公规则和面板限制。local.jq 应可重复应用。手工修改 config.json 后，定时、网络和办公更新会暂停，以免覆盖。核对后重新导入或手动应用订阅。请勿提交任何配置、密钥或备份。
- “订阅更新 → 定时更新”确认后移除旧版生成的订阅和 UI 定时行，保留其他任务。新任务每天按本地时区执行，不自动切换代理模式。更改订阅来源文件后需再次手动应用。面板更新只支持人工触发。

## 网络选择

“诊断与日志 → 网络诊断”列出 WAN 协议、接口在线情况、DNS 和 IPv6 数量、RA、流量卸载开关及全接口未认证访问风险。PPPoE 环境下模板使用自动出口检测，设置网络策略时保留明确绑定的接口，不把物理网卡写死为出口。若 fw4 软硬件卸载影响代理，先核对实际规则和旁路情况，脚本不关闭加速、不重拨、不重启网络。已有系统 IPv6 默认路由且 TUN 只有 IPv4 时会提示风险。

**TUN** 使用原生 auto_route、auto_redirect 与 fw4，保留固件防火墙。默认模板移除高端口统一直连规则。新模板和经过旧模板转换的配置默认使用 IPv4，端口 53 直连。第三方或导入的新版配置保留原有网络行为，在“网络与分流 → DNS 与 IPv6”中设置策略才会主动改写。网络策略以本仓库的出站标签及默认解析器为基础。

- `router` 保留路由器 DNS，TUN 的 dns_mode 为 disabled。适合已有 dnsmasq、本地域名、GL DNS 覆盖、AdGuard Home 或 VPN DNS 的环境。
- `hijack` 让 sing-box 接管匹配的 53 端口流量。先核对 [GL.iNet 4.10 DNS](https://docs.gl-inet.com/router/en/4/interface_guide/dns/) 和 VPN 策略，避免多方同时接管。路由器发往自身地址的查询、客户端加密 DNS 不一定走此路径。脚本不改 UCI、DHCP、RA 或系统 DNS。
- `ipv4` 仅在 sing-box DNS 内抑制 AAAA，不会关闭系统 IPv6。原生 IPv6、其他解析器和直连流量仍可能绕过。需要覆盖 IPv6 时选 TUN 的 `dual`，使用 fdfe:dcba:9876::1/126 并添加两条 IPv6 半默认路由，请核对地址冲突、上游连通性和防火墙。详见[官方 TUN 文档](https://github.com/SagerNet/sing-box/blob/v1.14.12/docs/configuration/inbound/tun.md)。
- **TProxy** 先在“网络与分流 → 代理模式”中指定可信 LAN 设备并启用独立 /etc/init.d/sbshell-tproxy，再选 IPv4 模板。监听 7895，守护服务根据 procd 与 TCP/UDP 端口状态维护 inet sbshell_tp、标记 0x5342、策略优先级和路由表 10990。仅处理该 LAN 未打标的 IPv4，路由器本机、IPv6、保留网段及已有标记的流量不作通用代理。检查 GL 多 WAN、VPN、网络加速及现有策略标记。冲突时不要清空 fw4。停止主服务或转回 TUN 后可在同一菜单禁用守护服务。脚本升级后运行中的守护服务沿用原版本直到重启。
- 旧版遗留的 /etc/nftables.conf、表 100 和规则由原管理方核对和清理。此版本不删除其他表，不写全局规则快照。

## 可选办公分流

默认关闭。将以下示例替换为实际获准使用的域名、网段、出站和 DNS 标签，保存在路由器 /etc/sing-box/office.local.json，权限 600。在“网络与分流 → 分流规则”中启用时读取本地副本，再次选择可关闭。修改源文件后关闭再启用。ip_cidr 可省略。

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

只装脚本或迁移入口不改端口。正式应用订阅或导入重建时，托管配置将启用的 Clash API 固定到 127.0.0.1:9095，每台路由器生成独立 panel.secret，mixed、HTTP 和 SOCKS 入站也限制到回环。通过 `ssh -L 9095:127.0.0.1:9095 root@路由器地址` 转发后访问本机 /ui/，密钥只在本机查看。面板使用第三方静态资源，请确认来源可信。通过“系统维护 → 控制面板”更新面板需要 unzip。

运行中的服务仅在候选校验通过后重启，默认检查 procd 运行状态和相应防火墙表。可自行提供仅 root 可写的 /etc/sbshell/healthcheck，在 20 秒内以退出码 0 表示本地 DNS 和关键业务可用。未提供时无法证明端到端可用。原本停止的服务保持停止，首次启动在“服务管理”中完成。

配置提交前保留最近三个自动快照，手动备份单独保留。“配置与订阅 → 备份恢复”可恢复配置、订阅、私有节点、策略、密钥和本机过滤器，procd 与办公源文件副本仅供参考。备份不包含内核、UI、缓存、系统 DNS 或防火墙。配置文件逐个原子替换，遇到错误会尝试恢复，断电或强制终止不保证多文件一致。请保留设备外加密备份，回退失败时从独立管理连接检查快照和 /etc/sing-box/.sbshell.*。若锁残留，确认没有更新进程后再处理 /var/run/sbshell.lock。

## Debian、Ubuntu 和 Armbian

仍由 [原 Debian 菜单](debian/menu.sh) 管理。OpenWrt 的事务更新、服务保护和恢复流程不适用于该目录。
