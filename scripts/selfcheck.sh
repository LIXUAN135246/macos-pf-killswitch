#!/bin/bash
# 只读自检：逐项输出 PASS / FAIL / SKIP。没有 FAIL 时退出码为 0。
# 不修改任何配置；控制接口只用 GET。不适用的项会自动 SKIP（由 config.sh 决定）。
#   bash scripts/selfcheck.sh
# 断网保护还没安装时，可设 KS_SELFCHECK_ALLOW_MISSING=1，让第 9 项记为 SKIP。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
ks_load_config || exit 1
FAILS=0
res(){
  case "$1" in
    PASS) echo "PASS  $2 | $3";;
    SKIP) echo "SKIP  $2 | $3";;
    *)    echo "FAIL  $2 | $3"; FAILS=$((FAILS+1));;
  esac
}
api(){ curl -s --noproxy '*' --max-time 5 --unix-socket "$MIHOMO_SOCK" "http://localhost$1"; }
HAVE_RUBY=0; command -v ruby >/dev/null 2>&1 && HAVE_RUBY=1
HAVE_PY=0; command -v python3 >/dev/null 2>&1 && HAVE_PY=1
# json_get <json> <kind> [arg]；kind: mode | now（取 proxies[arg].now）| direct（DIRECT 连接数与总数）
json_get(){
  if [ "$HAVE_RUBY" = 1 ]; then
    printf '%s' "$1" | ruby -rjson -e 'j=JSON.parse(STDIN.read); k=ARGV[0]; a=ARGV[1]
      if k=="mode" then puts j["mode"]
      elsif k=="now" then puts(j["now"])
      elsif k=="direct" then c=j["connections"]||[]; puts "#{c.count{|x| (x["chains"]||[]).include?("DIRECT")}} #{c.size}"
      end' "$2" "${3:-}" 2>/dev/null
  elif [ "$HAVE_PY" = 1 ]; then
    printf '%s' "$1" | python3 -c '
import sys, json
j = json.load(sys.stdin); k = sys.argv[1]
if k == "mode": print(j.get("mode"))
elif k == "now": print(j.get("now"))
elif k == "direct":
    c = j.get("connections") or []
    print(sum(1 for x in c if "DIRECT" in (x.get("chains") or [])), len(c))
' "$2" "${3:-}" 2>/dev/null
  fi
}
echo "自检时间：$(date '+%F %T %Z')"

# 1 代理客户端进程
if [ -n "$CLIENT_PROCESS" ]; then
  P="$(pgrep -x "$CLIENT_PROCESS" | head -1)"
  if [ -n "$P" ]; then res PASS "1 代理客户端运行" "$CLIENT_PROCESS pid=$P"; else res FAIL "1 代理客户端运行" "没找到进程 $CLIENT_PROCESS"; fi
else res SKIP "1 代理客户端运行" "未配置 CLIENT_PROCESS"; fi

# 2 TUN 路由条数
if [ -n "$TUN_IF" ] && [ -n "$TUN_ROUTE_COUNT" ]; then
  N="$(netstat -rn -f inet | awk -v d="$TUN_IF" '$NF==d && $3 ~ /G/' | wc -l | tr -d ' ')"
  if [ "$N" = "$TUN_ROUTE_COUNT" ]; then res PASS "2 $TUN_IF 的 IPv4 路由条数" "count=$N"; else res FAIL "2 $TUN_IF 的 IPv4 路由条数" "期望 ${TUN_ROUTE_COUNT}，实际 $N"; fi
else res SKIP "2 TUN 路由" "未配置 TUN_IF / TUN_ROUTE_COUNT"; fi

# 3 系统代理
if [ -n "$PROXY_PORT" ]; then
  PX="$(scutil --proxy 2>/dev/null)"; ok=1; ev=""
  for k in HTTP HTTPS SOCKS; do
    e="$(echo "$PX" | awk -v k="${k}Enable" '$1==k{print $3}')"
    h="$(echo "$PX" | awk -v k="${k}Proxy" '$1==k{print $3}')"
    p="$(echo "$PX" | awk -v k="${k}Port" '$1==k{print $3}')"
    if [ "$e" != 1 ] || [ "$h" != "$PROXY_HOST" ] || [ "$p" != "$PROXY_PORT" ]; then ok=0; fi
    ev="$ev $k=${e:-?}"
  done
  if [ "$ok" = 1 ]; then res PASS "3 系统代理指向 $PROXY_HOST:$PROXY_PORT" "$ev"; else res FAIL "3 系统代理指向 $PROXY_HOST:$PROXY_PORT" "${ev}（只适用于 HTTP/HTTPS/SOCKS 共用一个混合端口的客户端，否则请清空 PROXY_PORT）"; fi
else res SKIP "3 系统代理" "未配置 PROXY_PORT"; fi

# 4 Mihomo 模式与节点（只在配置了期望值时检查）
if [ -n "$MIHOMO_SOCK" ] && [ -S "$MIHOMO_SOCK" ] && { [ -n "$EXPECTED_MODE" ] || [ -n "$EXPECTED_NODE" ]; }; then
  ok=1; ev=""
  if [ -n "$EXPECTED_MODE" ]; then
    M="$(json_get "$(api /configs)" mode)"
    ev="mode=${M:-?}"
    [ "$M" = "$EXPECTED_MODE" ] || ok=0
  fi
  if [ -n "$EXPECTED_NODE" ]; then
    NOW="$(json_get "$(api "/proxies/$EXPECTED_NODE_GROUP")" now)"
    ev="$ev $EXPECTED_NODE_GROUP=${NOW:-?}"
    [ "$NOW" = "$EXPECTED_NODE" ] || ok=0
  fi
  if [ "$ok" = 1 ]; then res PASS "4 模式/节点符合预期" "$ev"; else res FAIL "4 模式/节点符合预期" "${ev}（期望 mode=${EXPECTED_MODE:-不检查} $EXPECTED_NODE_GROUP=${EXPECTED_NODE:-不检查}）"; fi
else res SKIP "4 模式/节点" "未配置 MIHOMO_SOCK 或期望值（脚本不假设任何节点名）"; fi

# 5 出口 IP
if [ -n "$PROXY_PORT" ]; then
  for pair in "HTTP:http" "SOCKS5:socks5h"; do
    nm="${pair%%:*}"; sch="${pair##*:}"
    ip="$(curl -s --max-time 10 -x "$sch://$PROXY_HOST:$PROXY_PORT" "$IP_CHECK_URL")"
    if [ -n "$EXPECTED_EXIT_IP" ]; then
      if [ "$ip" = "$EXPECTED_EXIT_IP" ]; then res PASS "5 出口（$nm 代理）" "等于预期出口"; else res FAIL "5 出口（$nm 代理）" "$(ks_mask_ip "$ip")"; fi
    else
      if [ -n "$ip" ]; then res PASS "5 出口（$nm 代理）" "有回应（未配置 EXPECTED_EXIT_IP，不比对）"; else res FAIL "5 出口（$nm 代理）" "不通"; fi
    fi
  done
else res SKIP "5 经代理出口" "未配置 PROXY_PORT"; fi
if [ "$CHECK_DIRECT_EXIT" = 1 ]; then
  ip="$(curl -s --max-time 10 --noproxy '*' "$IP_CHECK_URL")"
  if [ -n "$EXPECTED_EXIT_IP" ]; then
    if [ "$ip" = "$EXPECTED_EXIT_IP" ]; then res PASS "5 出口（不经系统代理 / TUN）" "等于预期出口"; else res FAIL "5 出口（不经系统代理 / TUN）" "$(ks_mask_ip "$ip")"; fi
  else
    if [ -n "$ip" ]; then res PASS "5 出口（不经系统代理 / TUN）" "有回应"; else res FAIL "5 出口（不经系统代理 / TUN）" "不通"; fi
  fi
else res SKIP "5 出口（TUN）" "CHECK_DIRECT_EXIT 不是 1"; fi

# 6 STUN
if [ "$CHECK_STUN" = 1 ] && [ "$HAVE_PY" = 1 ]; then
  STUN="$(python3 - <<'PY'
import socket, struct, os
def q(host, port):
    try:
        addr = socket.getaddrinfo(host, port, socket.AF_INET, socket.SOCK_DGRAM)[0][4]
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(4)
        s.sendto(struct.pack(">HHI", 1, 0, 0x2112A442) + os.urandom(12), addr)
        d, _ = s.recvfrom(2048); i = 20
        while i + 4 <= len(d):
            t, l = struct.unpack(">HH", d[i:i+4]); v = d[i+4:i+4+l]
            if t == 0x0020 and v[1] == 1:
                return socket.inet_ntoa(bytes(b ^ m for b, m in zip(v[4:8], b"\x21\x12\xa4\x42")))
            if t == 0x0001 and v[1] == 1:
                return socket.inet_ntoa(v[4:8])
            i += 4 + l + ((4 - l % 4) % 4)
    except Exception:
        return None
for h, p in (("stun.l.google.com", 19302), ("stun.cloudflare.com", 3478)):
    r = q(h, p)
    if r:
        print(r); break
else:
    print("")
PY
)"
  if [ -n "$EXPECTED_EXIT_IP" ]; then
    if [ "$STUN" = "$EXPECTED_EXIT_IP" ]; then res PASS "6 UDP/STUN 映射地址" "等于预期出口"; else res FAIL "6 UDP/STUN 映射地址" "$(ks_mask_ip "$STUN")"; fi
  else
    if [ -n "$STUN" ]; then res PASS "6 UDP/STUN 映射地址" "有回应（不比对）"; else res FAIL "6 UDP/STUN 映射地址" "无回应"; fi
  fi
else res SKIP "6 UDP/STUN" "CHECK_STUN 不是 1，或没有 python3"; fi

# 7 没有 DIRECT 连接
if [ -n "$MIHOMO_SOCK" ] && [ -S "$MIHOMO_SOCK" ]; then
  DC="$(json_get "$(api /connections)" direct)"
  if [ -z "$DC" ]; then res FAIL "7 没有 DIRECT 连接" "读不到连接列表（需要 ruby 或 python3）"
  elif [ "${DC%% *}" = 0 ]; then res PASS "7 没有 DIRECT 连接" "direct=0 total=${DC#* }"
  else res FAIL "7 没有 DIRECT 连接" "direct/total=$DC"; fi
else res SKIP "7 没有 DIRECT 连接" "未配置 MIHOMO_SOCK"; fi

# 8 主网卡所在服务的 IPv6 是否为仅本地链路
if [ "$CHECK_IPV6_LINKLOCAL" = 1 ]; then
  WID=""
  for k in $(echo "list Setup:/Network/Service/[^/]+/Interface" | scutil | awk '{print $NF}'); do
    if echo "show $k" | scutil | grep -q "DeviceName : $PRIMARY_IF"; then WID="${k%/Interface}"; break; fi
  done
  CM="$(echo "show $WID/IPv6" | scutil | awk -F' : ' '/ConfigMethod/{print $2}')"
  if [ "$CM" = LinkLocal ]; then res PASS "8 $PRIMARY_IF 的 IPv6" "ConfigMethod=$CM"; else res FAIL "8 $PRIMARY_IF 的 IPv6" "ConfigMethod=${CM:-未读到}"; fi
else res SKIP "8 IPv6 仅本地链路" "CHECK_IPV6_LINKLOCAL 不是 1"; fi

# 9 断网保护状态文件
if [ -r "$STATUS_FILE" ]; then
  KST="$(awk -F': ' '/^状态/{print $2}' "$STATUS_FILE")"
  KSN="$(awk -F': ' '/^规则条数/{print $2}' "$STATUS_FILE")"
  KSE="$(awk -F': ' '/^epoch/{print $2}' "$STATUS_FILE")"
  KSB="$(awk -F': ' '/^本机时间/{print $2}' "$STATUS_FILE")"
  AGE=$(( $(date +%s) - ${KSE:-0} ))
  MAXAGE=$(( CHECK_INTERVAL * 2 ))
  if [ "$KST" = "已启用" ] && [ "${KSN:-0}" -gt 0 ] && [ "$AGE" -le "$MAXAGE" ]; then
    res PASS "9 断网保护" "状态=$KST 规则=$KSN 更新于 ${KSB}（$AGE 秒前）"
  else
    res FAIL "9 断网保护" "状态=${KST:-未知} 规则=${KSN:-?} 更新于 ${KSB:-?}（$AGE 秒前，超过 $MAXAGE 秒算过期）"
  fi
elif [ "${KS_SELFCHECK_ALLOW_MISSING:-0}" = 1 ]; then res SKIP "9 断网保护" "状态文件不存在（尚未安装）"
else res FAIL "9 断网保护" "状态文件不存在（未安装或未开启：${STATUS_FILE}）"; fi

echo "结果：FAIL 数=$FAILS"
[ "$FAILS" = 0 ] && exit 0 || exit 1
