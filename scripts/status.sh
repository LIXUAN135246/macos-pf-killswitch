#!/bin/bash
# 查看状态（需要 root 才能读取 pf 规则）。只读，不做任何修改。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
ks_load_config || exit 1
echo "查看时间：$(date '+%F %T %Z')"
B="$(pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c 'block return out')"
N="$(pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c .)"
PF="$(pfctl -s info 2>/dev/null | awk '/Status:/{print $2}')"
if [ "$B" -ge 2 ] && [ "$PF" = Enabled ]; then
  echo "断网保护：开启中（规则 $N 条）"
else
  echo "断网保护：没有开启（规则 $N 条，pf=${PF:-未知}）"
fi
if launchctl print "system/$LABEL" >/dev/null 2>&1; then
  echo "自动检查（每 ${CHECK_INTERVAL} 秒）：运行中；重启后会自动开启"
else
  echo "自动检查：已停止；重启后不会自动开启"
fi
echo "放行：本地局域网、DHCP、mDNS、IPv6 链路本地，以及 $RELAY_IP:$RELAY_PORT ($RELAY_PROTO)（只有这一个代理服务器）"
[ -f "$INSTALL_DIR/killswitch.anchor" ] && echo "保护的网卡：$(sed -n 's/^ks_ifs = "{ \(.*\) }"$/\1/p' "$INSTALL_DIR/killswitch.anchor")；新插的网卡不在保护范围"
if [ -f "$STATUS_FILE" ]; then echo "--- 状态文件 ---"; cat "$STATUS_FILE"; echo "---------------"; fi
if [ -n "$CLIENT_PROCESS" ]; then
  if pgrep -x "$CLIENT_PROCESS" >/dev/null; then echo "代理客户端（${CLIENT_PROCESS}）：运行中"; else echo "代理客户端（${CLIENT_PROCESS}）：没有运行"; fi
fi
if [ -n "$PROXY_PORT" ]; then
  IP="$(curl -s --max-time 5 -x "http://$PROXY_HOST:$PROXY_PORT" "$IP_CHECK_URL")"
  echo "经代理上网：$(ks_mask_ip "$IP")"
fi
IP2="$(curl -s --max-time 5 --noproxy '*' "$IP_CHECK_URL")"
echo "不经系统代理上网（用 TUN 的客户端开着时仍会被它接管）：$(ks_mask_ip "$IP2")"
echo "正常：保护开启 + 代理客户端运行 -> 两行都是预期出口；代理客户端没运行 -> 两行都不通"
exit 0
