---
name: macos-pf-killswitch
description: 在 macOS 上用 pf 防火墙为代理/VPN 做断网保护（kill switch）：只放行局域网和指定代理服务器，代理客户端挂掉时拦截其余出站，避免真实 IP 直连泄漏。当用户要「断网保护」「kill switch」「代理掉线不泄漏」「Clash/Mihomo strict-route 在 Mac 上不起作用怎么办」，或要安装、检查、关闭、卸载这个保护时使用。Use when a user wants a pf-based proxy kill switch on macOS, or wants to install, check, disable or uninstall one.
---

# macos-pf-killswitch（给 AI 助手的操作规程）

这个仓库用 pf anchor 做 macOS 代理断网保护。安装它会修改系统防火墙和启动项，操作不当会让用户断网。请严格按下面的规则做。

## 安全规则（必须遵守）

1. **先只读，再动手。** 先运行不改系统的命令：bash scripts/generate-anchor.sh、bash scripts/selfcheck.sh、networksetup -listallhardwareports、pfctl -nvf（语法检查）。把发现和打算做的改动讲给用户，得到同意后才改。
2. **改之前先备份，并告诉用户怎么回滚。** enable.sh 会备份 pf 状态；你还要确认用户知道一行卸载命令（见 README「把自己锁在外面了怎么办」）。
3. **不要显示任何凭据。** 不要打印、复述或上传：代理服务器 IP 以外的任何节点参数、UUID、密码、密钥、Reality 参数、完整分享链接。对比配置时只报告每个字段「一致 / 不一致」。status.sh 默认会把 IP 打码，不要绕过。
4. **sudo 密码由用户自己输入。** 不要读取、记录或代填密码；需要管理员权限的命令，告诉用户在自己的终端里运行，或让用户双击 macos-launchers/ 里的文件。
5. **一次只改一个变量。** 不要同时换服务器、网卡、模式；失败了就停下并报告，不要接连试多种修法。
6. **关闭或卸载保护之前，先让用户退出 AI 类应用并用 Command+Q 退出浏览器**，否则它们可能在没有保护的情况下直连。
7. **不要把服务器 IP、用户名、节点名写进会公开的文件。** 公开仓库前运行 bash scripts/prepublish-check.sh。
8. 不改 /etc/pf.conf，不使用 launchctl disable，不修改别的程序的网络设置（代理客户端、DNS、路由），除非用户明确同意。
9. 不要在用户没要求的情况下自动绕过强制门户登录、验证码等需要人工的步骤。

## 标准流程

1. **了解环境（只读）：** macOS 版本、代理客户端、代理服务器 IPv4 / 端口 / 协议（向用户要，不要从配置文件里翻出来再回显）、网卡列表。
2. **写配置：** cp config.example.sh config.sh，帮用户填好 RELAY_IP、RELAY_PORT、RELAY_PROTO 等。config.sh 不能提交到 git。
3. **预览：** bash scripts/generate-anchor.sh，让用户确认网卡和放行名单。
4. **安装：** 让用户在自己的终端运行 sudo bash scripts/enable.sh（或双击 macos-launchers/3 开启保护.command）。
5. **验证：** sudo bash scripts/status.sh、bash scripts/selfcheck.sh，然后按 docs/演练检查清单.md 做真实演练。验收报告分「已通过 / 失败 / 未验证 / 需要修复」，每项带证据；没有做过的项目写「未验证」，不要写「通过」。
6. **关闭 / 卸载：** disable.sh / uninstall.sh，同样由用户在自己的终端运行。

## 常见问题

- 上不了网：先查代理客户端是否在运行、config.sh 的 RELAY_* 是否和客户端一致；必要时让用户运行卸载命令。
- 换了节点或新插了网卡：改 config.sh 后重新 enable.sh。
- 酒店/机场的网页登录 Wi-Fi：先关闭保护，登录后再开启。
- 不要用单次 curl、一个出口 IP 或「日志里没有报错」来宣称成功，验收要有真实的浏览器/应用使用。

## 文件

- scripts/：全部脚本；config.example.sh：配置模板；docs/：使用说明和演练清单；README.md：完整说明（中文为主，文末有英文简介）。
