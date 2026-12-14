# macos-pf-killswitch：macOS 代理断网保护（pf Kill Switch）

用 macOS 自带的 pf 防火墙做一个「断网保护」：只放行本机局域网和你的代理服务器，其余出站流量一律拦截。
这样即使代理客户端（Clash / Mihomo / sing-box / V2Ray 等）崩溃、被退出、或 TUN 路由掉了，你的真实 IP 也不会悄悄直连出去，而是直接断网。

> English summary is at the bottom. / 英文简介见文末。

## 它能做什么 / 不能做什么（威胁模型）

**能做的**

- 代理客户端意外退出、TUN 网卡消失、路由被改回时，物理网卡上的出站流量会被拦住（不是直连泄漏）。
- 只放行到你指定的代理服务器 IP:端口（默认 TCP）。其他所有 IPv4、IPv6 全局出站都被拦截。
- 保留局域网必需的东西：DHCP、本网段、mDNS、IGMP、IPv6 本地链路（fe80::/10、ff02::/16）。
- 开机自动恢复，之后每 5 分钟检查一次，规则被冲掉会自动补上。

**不能做的**

- 它不是匿名工具，不能防浏览器指纹、账号关联、时区/语言泄露、WebRTC 以外的各种识别手段。
- 它不管入站，不管 lo0、utun*（本机回环和代理客户端的 TUN）。
- 新出现的网卡（比如新插的 USB 网卡）不在保护范围里，需要重新运行 enable.sh。
- 你换了另一台代理服务器（IP 变了）以后，必须同步修改 config.sh 并重新 enable，否则会被拦住。
- 它保护的是「代理软件挂了」这一类泄漏，不保证系统每个角落（比如其他 VPN、虚拟机网桥）都没有路径。

## 为什么用 pf，而不是代理客户端自带的 strict-route

Mihomo v1.19.33 使用的 sing-tun v0.4.28 里，StrictRoute 只在 Linux 和 Windows 的实现里被读取，macOS 上这个选项没有效果
（这是对源码的检查结论，在测试机上没有看到它阻止泄漏）。所以在 macOS 上要用系统层的 pf 来兜底。

## 测试环境

- Apple 芯片 Mac，macOS 27.2.1
- Clash Verge Rev 2.5.10，Mihomo v1.19.33，全局模式 + TUN + 系统代理
- 完整演练全部通过（见 docs/演练检查清单.md），包括重启后自动恢复
- 脚本兼容 macOS 自带的 bash 3.2；pf 规则语法用 pfctl -nf 检查通过

没在其他系统版本、其他代理客户端上做过完整验证，请自己跑一遍演练清单。

## 它是怎么装的（先了解再动手）

- 规则放在 pf 的 anchor「com.apple/<LABEL>」里，系统本来就带 anchor "com.apple/*"，所以**不修改 /etc/pf.conf**。
- 安装目录是 /Library/Application Support/pf-killswitch/（root 所有），里面有一份 config.sh 的副本，守护进程不依赖你的仓库目录。
- 一个 LaunchDaemon（/Library/LaunchDaemons/<LABEL>.plist）开机运行并每 300 秒运行一次加载脚本，脚本是幂等的：规则在就不动，不在才补。
- 状态写到 /var/run/pf-killswitch.status（root 写入，原子替换）。
- 用 pfctl -E 拿到启用令牌，关闭时用 pfctl -X 释放，不影响别的程序对 pf 的使用。
- enable.sh 在改动前会把当前 pf 状态备份到你家目录的 pf-killswitch-backups/ 里。

## 安装

1. 把仓库放在一个固定位置（装完后可以删除，守护进程不依赖它）。
2. 准备配置：

   ~~~bash
   cp config.example.sh config.sh
   open -e config.sh        # 把 RELAY_IP 改成你自己的代理服务器 IPv4
   ~~~

   最少要改的是 RELAY_IP、RELAY_PORT、RELAY_PROTO。示例里的 203.0.113.10 是文档保留地址，enable.sh 会拒绝安装它。
   RELAY_IP 只能是 IPv4 地址，不能写域名（pf 规则在加载时解析域名，不稳定，而且域名一变就把你锁在外面）。
3. 先看会生成什么规则（不需要 root，什么都不会改）：

   ~~~bash
   bash scripts/generate-anchor.sh
   ~~~

   查看本机网卡编号：networksetup -listallhardwareports。如果自动识别的网卡不对，在 config.sh 里手写 INTERFACES。
4. 安装并开启（需要你自己输入 sudo 密码）：

   ~~~bash
   sudo bash scripts/enable.sh
   ~~~

5. 查看状态：sudo bash scripts/status.sh。
6. **跑一遍 docs/演练检查清单.md**。特别要确认：退出代理客户端后网络确实断了；重新打开后恢复；重启后保护仍在。

也可以用 macos-launchers/ 里带中文名字的 .command 文件双击操作（查看状态 / 关闭保护 / 开启保护 / 彻底卸载）。

## 卸载 / 关闭

| 想做什么 | 命令 |
| --- | --- |
| 暂时关闭（重启后也不会自动回来） | sudo bash scripts/disable.sh |
| 重新开启 | sudo bash scripts/enable.sh |
| 彻底卸载 | sudo bash scripts/uninstall.sh |

关闭保护之前，请先退出所有 AI 类应用和浏览器（Command+Q）。没有保护时它们可能走直连。

## 把自己锁在外面了怎么办（最重要，请提前记下来）

断网保护生效时，如果代理挂了或者配置写错了，你会上不了网，也就查不到这份说明。**请先把这一节打印或存到手机上。**

一行命令（只要 Mac 上还能打开「终端」）：

~~~bash
sudo bash "/Library/Application Support/pf-killswitch/uninstall.sh"
~~~

如果连安装目录都找不到了，手动撤销（把 com.example.pf-killswitch 换成你 config.sh 里的 LABEL）：

~~~bash
sudo launchctl bootout system/com.example.pf-killswitch
sudo rm -f /Library/LaunchDaemons/com.example.pf-killswitch.plist
sudo pfctl -a com.apple/com.example.pf-killswitch -F all
sudo pfctl -f /etc/pf.conf
~~~

最后一条会让 pf 回到系统默认规则。如果你原来没有自己启用过 pf，再执行 sudo pfctl -d 把 pf 彻底关掉。
也可以先试试：断开 Wi-Fi 再重连，或者换一个网络（手机热点），这不会解除保护，只是帮你判断是不是代理问题。

## 酒店 / 机场 / 咖啡馆等需要网页登录的 Wi-Fi

这类网络要求先打开一个网页登录（强制门户）。断网保护会拦住到门户页面的连接，所以：

1. 先「关闭保护」（disable.sh，或双击「2 关闭保护」）。在此之前退出 AI 应用和浏览器。
2. 在没有代理的状态下完成门户登录（建议只用来登录，不要做别的）。
3. 登录完成、代理客户端连上之后，再「开启保护」（enable.sh）。

## 已知限制

- 新网卡不在保护范围内：插了新的 USB 网卡或雷雳以太网转接头后，重新运行 sudo bash scripts/enable.sh。
- 换代理服务器 IP 必须改 config.sh 并重新 enable。多台服务器可以在 RELAY_IP 里用空格隔开。
- 只放行 RELAY_PORT 一个端口和协议。
- 局域网内的设备能互相访问；如果你对局域网也不信任，这个工具不适合你。
- 目前没有在多用户、MDM 管理的设备、企业 VPN 环境里验证。

## 自检

~~~bash
bash scripts/selfcheck.sh
~~~

只读，不会改任何东西。输出 PASS / FAIL / SKIP，没有 FAIL 时退出码为 0。检查项里和 Clash/Mihomo 相关的部分（TUN 路由、模式、节点、DIRECT 连接）
只有在 config.sh 里配置了才会检查，没配置就自动 SKIP。节点名由你自己在 EXPECTED_NODE 里填写，脚本不假设任何节点名。

## 目录

~~~text
macos-pf-killswitch/
├── README.md                  本文件
├── SKILL.md                   给 AI 助手用的操作规程（也可以不用）
├── LICENSE                    MIT
├── config.example.sh          配置模板，复制为 config.sh 再改
├── scripts/
│   ├── lib.sh                 公共函数（读配置、生成规则、打码）
│   ├── generate-anchor.sh     只生成并打印规则，不需要 root
│   ├── enable.sh              安装并开启（备份、检查语法、装守护进程）
│   ├── disable.sh             关闭并移除守护进程
│   ├── uninstall.sh           彻底卸载
│   ├── status.sh              查看状态（IP 默认打码）
│   ├── killswitch-load.sh     守护进程运行的加载脚本（幂等）
│   ├── pf-killswitch.plist.template
│   ├── selfcheck.sh           只读自检
│   └── prepublish-check.sh    公开仓库前的泄漏检查
├── macos-launchers/           可选，双击运行的 .command 文件
├── examples/                  示例网卡列表和示例规则
└── docs/                      使用说明、演练检查清单
~~~

## 常见问题

**装上以后完全上不了网？** 先确认代理客户端在运行；确认 config.sh 的 RELAY_IP、端口、协议和客户端里节点的一致；
用 sudo bash scripts/status.sh 看状态。实在不行用上面的一行命令卸载。

**换了节点/机场就断了？** 这是设计如此：只放行 RELAY_IP。改 config.sh 后重新 sudo bash scripts/enable.sh。

**能不能写域名？** 不能。要写节点服务器的 IPv4。如果用了 CDN/多 IP 的节点，这个工具不太适合。

**会不会影响 Tailscale、AirDrop、投屏？** 局域网和 IPv6 本地链路、mDNS 是放行的，所以 AirDrop/投屏一般可用；
Tailscale 等走公网的连接，如果不经过你的代理通道，会被拦截。

**为什么状态里 IP 被隐藏？** 为了截图或贴日志时不泄露。只有等于你配置的 EXPECTED_EXIT_IP 才显示。

**怎么确认是真的有效？** 只看规则条数不算数，请按 docs/演练检查清单.md 做真实演练：退出代理客户端，看浏览器是不是断网；
同时用 curl --interface en0 之类的命令确认直连被拦截。

## 发布前检查（给想 fork 或提交的人）

~~~bash
bash scripts/prepublish-check.sh
~~~

它会检查有没有真实 IP、UUID、代理分享链接、私钥。你自己的 IP、用户名、节点名可以写进 scripts/banned.local.txt（每行一个正则，已被 .gitignore 忽略），脚本也会逐条检查。

## 免责声明

本项目按「现状」提供，不做任何担保（见 LICENSE）。它会修改系统防火墙和启动项，使用前请阅读脚本、先备份，风险自负。
它不能保证匿名，也不构成法律或安全建议。请遵守你所在地区的法律法规，只在你有权管理的设备和网络上使用。

---

## English summary

**macos-pf-killswitch** is a small macOS (pf) kill switch for proxy / VPN users. It loads a pf anchor that, on the physical interfaces
(Wi-Fi, Ethernet adapters, Thunderbolt bridge), allows only the local network (DHCP, mDNS, IGMP, IPv6 link-local) and traffic to your proxy server
(`RELAY_IP:RELAY_PORT`, TCP by default) and blocks everything else. If your proxy client crashes or its TUN routes disappear, traffic is blocked instead of leaking directly.
It does not modify /etc/pf.conf, installs a LaunchDaemon that re-checks every 300 s, and everything is driven by one `config.sh`.

- Why pf: in Mihomo v1.19.33 (sing-tun v0.4.28) `strict-route` is only read by the Linux and Windows code paths, so it does nothing on macOS.
- Tested on Apple silicon, macOS 27.2.1, Clash Verge Rev 2.5.10 / Mihomo 1.19.33. Other setups are untested.
- Quick start: `cp config.example.sh config.sh`, set `RELAY_IP`, run `bash scripts/generate-anchor.sh` to preview, then `sudo bash scripts/enable.sh`.
- Lock-out recovery: `sudo bash "/Library/Application Support/pf-killswitch/uninstall.sh"`.
- Not an anonymity tool. Use at your own risk and follow your local laws. MIT license.
