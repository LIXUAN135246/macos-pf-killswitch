# config.example.sh —— 配置模板。
# shellcheck disable=SC2034
# 用法：cp config.example.sh config.sh，然后编辑 config.sh（config.sh 已被 .gitignore 忽略，不会被提交）。
# 格式限制（出于安全）：只允许「变量名="值"」和 # 注释，值里不能出现 $、反引号、反斜杠。

# ===== 必填 =====
# 代理服务器（你的代理客户端实际连接的那台服务器）的 IPv4 地址。多台用空格隔开。只能写 IP，不能写域名。
# 下面是文档保留的示例地址，装之前一定要改成你自己的，否则 enable.sh 会拒绝安装。
RELAY_IP="203.0.113.10"
# 代理服务器端口，和协议（tcp 或 udp）。Reality/VLESS/Trojan/Shadowsocks(TCP) 通常是 tcp。
RELAY_PORT="443"
RELAY_PROTO="tcp"

# ===== 网卡 =====
# auto = 用 networksetup -listallhardwareports 自动挑出 Wi-Fi、以太网（含转接头/USB 网卡）、雷雳网桥等；
# 也可以手工写，例如 INTERFACES="en0 en5"。查看本机网卡：networksetup -listallhardwareports
INTERFACES="auto"
# 主网卡（Wi-Fi 通常是 en0），一定会被保护
PRIMARY_IF="en0"

# ===== 名称与路径（一般不用改）=====
LABEL="com.example.pf-killswitch"
INSTALL_DIR="/Library/Application Support/pf-killswitch"
CHECK_INTERVAL="300"

# ===== 状态显示与自检（都是可选的）=====
# 预期的出口 IP（你的代理出口 IP）。填了以后，查看状态时只有等于它才显示原值，其他 IP 一律打码。
EXPECTED_EXIT_IP=""
# 代理客户端的本地混合端口（HTTP/SOCKS5 都监听的那个端口）。留空则跳过经代理的检查。
PROXY_HOST="127.0.0.1"
PROXY_PORT=""
# 用来查看出口 IP 的网址
IP_CHECK_URL="https://api.ipify.org"
# 代理客户端的进程名（用 pgrep 检查是否在运行）。Clash Verge Rev 的内核进程名是 verge-mihomo。留空则跳过。
CLIENT_PROCESS=""

# ----- 以下只对 Clash / Mihomo 类客户端有意义，不用的话保持空 -----
# TUN 网卡名和它应有的 IPv4 路由条数（先在你自己的机器上用 netstat -rn -f inet 数一下，不要照抄别人的数字）
TUN_IF=""
TUN_ROUTE_COUNT=""
# Mihomo 控制接口的 unix socket 路径（只用 GET 读取）。留空则跳过。
MIHOMO_SOCK=""
# 期望的模式（global / rule），留空则不检查
EXPECTED_MODE=""
# 期望的节点组和选中的节点，留空则不检查（脚本不假设任何节点名）
EXPECTED_NODE_GROUP="GLOBAL"
EXPECTED_NODE=""
# 是否检查「不经系统代理（走 TUN）」的出口、STUN 的出口、主网卡的 IPv6 是否为仅本地链路（1=检查）
CHECK_DIRECT_EXIT="0"
CHECK_STUN="0"
CHECK_IPV6_LINKLOCAL="0"
