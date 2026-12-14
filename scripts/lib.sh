#!/bin/bash
# shellcheck disable=SC2034
# lib.sh - 公共函数。由其他脚本 source，不要单独运行。兼容 macOS 自带的 bash 3.2。
KS_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 找配置文件：优先环境变量 KS_CONFIG；其次与本脚本同目录（安装后）；最后是仓库根目录（未安装时）
ks_find_config() {
  local c
  if [ -n "${KS_CONFIG:-}" ]; then
    if [ -f "$KS_CONFIG" ]; then echo "$KS_CONFIG"; return 0; fi
    return 1
  fi
  for c in "$KS_LIB_DIR/config.sh" "$KS_LIB_DIR/../config.sh"; do
    if [ -f "$c" ]; then echo "$c"; return 0; fi
  done
  return 1
}

# 读取配置。出于安全，config 只允许「变量名="值"」和 # 注释，不允许命令、$、反引号等。
ks_load_config() {
  local cfg bad
  cfg="$(ks_find_config)" || { echo "找不到 config.sh。请先：cp config.example.sh config.sh，再编辑里面的 RELAY_IP 等项。" >&2; return 1; }
  bad="$(grep -nvE '^[[:space:]]*(#.*)?$|^[[:space:]]*[A-Z][A-Z0-9_]*=("[^"$`\\]*"|[^[:space:]"$`\\;&|<>()]*)[[:space:]]*(#.*)?$' "$cfg" | cut -d: -f1 | tr '\n' ' ')"
  if [ -n "$bad" ]; then
    echo "配置文件格式不对：只允许「变量名=\"值\"」和 # 注释。有问题的行号：$bad" >&2
    return 1
  fi
  KS_CONFIG_FILE="$cfg"
  # shellcheck disable=SC1090
  . "$cfg"
  : "${LABEL:=com.example.pf-killswitch}"
  : "${INSTALL_DIR:=/Library/Application Support/pf-killswitch}"
  : "${RELAY_IP:=}"
  : "${RELAY_PORT:=443}"
  : "${RELAY_PROTO:=tcp}"
  : "${INTERFACES:=auto}"
  : "${PRIMARY_IF:=en0}"
  : "${IFACE_PORT_REGEX:=Wi-Fi|AirPort|Ethernet|LAN|Thunderbolt Bridge|iPhone USB|Bluetooth PAN}"
  : "${CHECK_INTERVAL:=300}"
  : "${STATUS_FILE:=/var/run/pf-killswitch.status}"
  : "${TOKEN_FILE:=/var/run/pf-killswitch.tokens}"
  : "${LOG_FILE:=/var/log/pf-killswitch.log}"
  : "${EXPECTED_EXIT_IP:=}"
  : "${IP_CHECK_URL:=https://api.ipify.org}"
  : "${PROXY_HOST:=127.0.0.1}"
  : "${PROXY_PORT:=}"
  : "${CLIENT_PROCESS:=}"
  : "${TUN_IF:=}"
  : "${TUN_ROUTE_COUNT:=}"
  : "${MIHOMO_SOCK:=}"
  : "${EXPECTED_MODE:=}"
  : "${EXPECTED_NODE_GROUP:=GLOBAL}"
  : "${EXPECTED_NODE:=}"
  : "${CHECK_DIRECT_EXIT:=0}"
  : "${CHECK_STUN:=0}"
  : "${CHECK_IPV6_LINKLOCAL:=0}"
  ANCHOR="com.apple/${LABEL}"
  PLIST="/Library/LaunchDaemons/${LABEL}.plist"
  return 0
}

ks_is_ipv4() {
  local IFS=. o
  set -- $1
  [ $# -eq 4 ] || return 1
  for o in "$@"; do
    case "$o" in ""|*[!0-9]*) return 1;; esac
    [ "$o" -le 255 ] || return 1
  done
  return 0
}

ks_validate_config() {
  local ip
  case "$LABEL" in ""|*[!A-Za-z0-9._-]*) echo "LABEL 只能包含字母、数字、点、下划线和减号" >&2; return 1;; esac
  if ! printf '%s' "$INSTALL_DIR" | grep -qE '^/[A-Za-z0-9 ._/-]+$'; then echo "INSTALL_DIR 必须是绝对路径，且只含字母数字、空格、点、下划线、减号、斜杠" >&2; return 1; fi
  case "$RELAY_PROTO" in tcp|udp) ;; *) echo "RELAY_PROTO 只能是 tcp 或 udp" >&2; return 1;; esac
  case "$RELAY_PORT" in ""|*[!0-9]*) echo "RELAY_PORT 必须是数字" >&2; return 1;; esac
  if [ "$RELAY_PORT" -lt 1 ] || [ "$RELAY_PORT" -gt 65535 ]; then echo "RELAY_PORT 必须在 1-65535 之间" >&2; return 1; fi
  case "$CHECK_INTERVAL" in ""|*[!0-9]*) echo "CHECK_INTERVAL 必须是数字（秒）" >&2; return 1;; esac
  if [ -z "$RELAY_IP" ]; then echo "RELAY_IP 没填：请填代理服务器的 IPv4 地址（多个用空格隔开）" >&2; return 1; fi
  for ip in $RELAY_IP; do
    ks_is_ipv4 "$ip" || { echo "RELAY_IP 里有不是 IPv4 的内容：${ip}（不支持域名，请填 IP）" >&2; return 1; }
  done
  return 0
}

# 解析网卡列表：从 networksetup 里按 IFACE_PORT_REGEX 自动挑选（测试时可用 KS_HWPORTS_FILE 指向保存好的输出）
ks_detect_interfaces() {
  local src=""
  if [ -n "${KS_HWPORTS_FILE:-}" ] && [ -f "$KS_HWPORTS_FILE" ]; then
    src="$(cat "$KS_HWPORTS_FILE")"
  elif command -v networksetup >/dev/null 2>&1; then
    src="$(networksetup -listallhardwareports 2>/dev/null)"
  fi
  printf '%s\n' "$src" | awk -v re="$IFACE_PORT_REGEX" -F': ' '/^Hardware Port:/{port=$2} /^Device:/{ if (port ~ re) print $2 }'
}

ks_interfaces() {
  local list i
  if [ "$INTERFACES" = auto ]; then
    list="$(ks_detect_interfaces | tr '\n' ' ') $PRIMARY_IF"
  else
    list="$INTERFACES $PRIMARY_IF"
  fi
  for i in $list; do
    if ! printf '%s' "$i" | grep -qE '^[a-z]+[0-9]+$'; then echo "无效的网卡名：$i" >&2; return 1; fi
  done
  printf '%s\n' $list | sort -u | tr '\n' ' ' | sed 's/ *$//'
}

# 生成 pf 规则（输出到标准输出）
ks_render_anchor() {
  local ifs ifset i relay flags n
  ifs="$(ks_interfaces)" || return 1
  ifset="$(printf '%s' "$ifs" | sed 's/ /, /g')"
  set -- $RELAY_IP
  n=$#
  if [ "$n" -gt 1 ]; then relay="{ $(printf '%s' "$RELAY_IP" | tr -s ' ' | sed 's/ /, /g') }"; else relay="$RELAY_IP"; fi
  flags=""
  [ "$RELAY_PROTO" = tcp ] && flags=" flags any"
  echo "# 由 generate-anchor.sh 根据 config.sh 自动生成，请不要手工修改（改 config.sh 后重新运行 enable.sh）。"
  echo "# 只管下面这些网卡的出站流量；不涉及 lo0、utun*（代理客户端的 TUN 等）和入站。"
  echo "# 新出现的网卡（例如新插的 USB 网卡）不在保护范围内。"
  echo "ks_ifs = \"{ ${ifset} }\""
  echo ""
  echo "# 1) 各网卡所在的局域网（跟随当前网络，不写死网段）"
  for i in $ifs; do
    echo "pass out quick on ${i} inet from any to (${i}:network) flags any keep state"
  done
  echo ""
  echo "# 2) DHCP"
  echo "pass out quick on \$ks_ifs inet proto udp from any port 68 to any port 67 keep state"
  echo "# 3) IPv4 mDNS 和组播成员报告"
  echo "pass out quick on \$ks_ifs inet proto udp from any to 224.0.0.251 port 5353 keep state"
  echo "pass out quick on \$ks_ifs inet proto igmp from any to 224.0.0.0/4 allow-opts keep state"
  echo "# 4) IPv6 链路本地与链路组播（所有协议），不放行任何全局 IPv6"
  echo "pass out quick on \$ks_ifs inet6 from any to { fe80::/10, ff02::/16 } flags any allow-opts keep state"
  echo "# 5) 只放行到代理服务器的连接（切换到其他服务器 IP 会被拦截）"
  echo "pass out quick on \$ks_ifs inet proto ${RELAY_PROTO} from any to ${relay} port ${RELAY_PORT}${flags} keep state"
  echo "# 6) 上述网卡的其余出站一律拦截"
  echo "block return out quick on \$ks_ifs inet all"
  echo "block return out quick on \$ks_ifs inet6 all"
}

# 生成 LaunchDaemon plist（输出到标准输出）
ks_render_plist() {
  sed -e "s|@LABEL@|${LABEL}|g" -e "s|@INSTALL_DIR@|${INSTALL_DIR}|g" -e "s|@LOG_FILE@|${LOG_FILE}|g" -e "s|@INTERVAL@|${CHECK_INTERVAL}|g" "$KS_LIB_DIR/pf-killswitch.plist.template"
}

# 原子写状态文件（root 所有，所有人可读）：标准输入 -> STATUS_FILE
ks_write_status() {
  local tmp="${STATUS_FILE}.tmp.$$"
  cat > "$tmp" && chown root:wheel "$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$STATUS_FILE"
}

# 显示 IP 时打码：只有等于 EXPECTED_EXIT_IP 才显示原值
ks_mask_ip() {
  if [ -z "$1" ]; then echo "不通"
  elif [ -n "$EXPECTED_EXIT_IP" ] && [ "$1" = "$EXPECTED_EXIT_IP" ]; then echo "$1"
  elif [ -n "$EXPECTED_EXIT_IP" ]; then echo "非预期出口，已隐藏"
  else echo "已联网（未配置 EXPECTED_EXIT_IP，IP 已隐藏）"
  fi
}
