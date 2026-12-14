#!/bin/bash
# 开启保护（安装 + 启用），需要 root：sudo bash scripts/enable.sh
# 首次运行会安装；之后每次运行都会：备份 pf 状态 -> 按 config.sh 重新生成规则 -> 语法检查 -> 加载 -> 启动自动检查。
set -u
SRC="$(cd "$(dirname "$0")" && pwd)"
. "$SRC/lib.sh"
[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo bash $0"; exit 1; }
ks_load_config || exit 1
ks_validate_config || exit 1
for ip in $RELAY_IP; do
  case "$ip" in
    203.0.113.*|198.51.100.*|192.0.2.*)
      if [ "${KS_ALLOW_EXAMPLE_IP:-0}" != 1 ]; then
        echo "RELAY_IP 还是文档里的示例地址（${ip}）。装上去会把你的网络全部拦住。请先把 config.sh 里的 RELAY_IP 改成你的代理服务器地址。"
        exit 1
      fi;;
  esac
done
DIR="$INSTALL_DIR"
FILES="lib.sh killswitch-load.sh enable.sh disable.sh status.sh uninstall.sh generate-anchor.sh selfcheck.sh pf-killswitch.plist.template"

SU="${SUDO_USER:-root}"
printf '%s' "$SU" | grep -qE '^[A-Za-z0-9._-]+$' || SU=root
HOME_DIR="$(eval echo "~$SU")"
BK="${KS_BACKUP_ROOT:-$HOME_DIR/pf-killswitch-backups}/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK" || { echo "无法创建备份目录 $BK"; exit 2; }
echo "1/5 备份当前 pf 状态到：$BK"
pfctl -s info > "$BK/pfctl-info.txt" 2>&1
pfctl -sr > "$BK/pfctl-rules.txt" 2>&1
pfctl -sA > "$BK/pfctl-anchors.txt" 2>&1
pfctl -s References > "$BK/pfctl-tokens.txt" 2>&1
cp /etc/pf.conf "$BK/pf.conf.copy"
chown -R "$SU" "$BK" 2>/dev/null

echo "2/5 根据 config.sh 生成规则并检查语法"
TMP="$(mktemp /tmp/pf-killswitch-check.XXXXXX)"
ks_render_anchor > "$TMP" || { echo "生成规则失败"; rm -f "$TMP"; exit 3; }
if ! pfctl -a "$ANCHOR" -nf "$TMP" >/dev/null 2>&1; then
  echo "规则语法错误，已停止，没有做任何改动。"; rm -f "$TMP"; exit 3
fi
echo "   保护的网卡：$(ks_interfaces)"
echo "   放行的代理服务器：$RELAY_IP 端口 $RELAY_PORT ($RELAY_PROTO)"

echo "3/5 复制文件到 $DIR"
mkdir -p "$DIR" || exit 2
if [ "$SRC" != "$DIR" ]; then
  for f in $FILES; do
    [ -f "$SRC/$f" ] || continue
    install -m 755 -o root -g wheel "$SRC/$f" "$DIR/$f" || { echo "复制 $f 失败"; exit 2; }
  done
  install -m 644 -o root -g wheel "$KS_CONFIG_FILE" "$DIR/config.sh" || exit 2
fi
install -m 644 -o root -g wheel "$TMP" "$DIR/killswitch.anchor" || exit 2
rm -f "$TMP"

echo "4/5 加载规则，启动自动检查（开机自动开启，之后每 ${CHECK_INTERVAL} 秒检查一次）"
pfctl -a "$ANCHOR" -F all >/dev/null 2>&1
ks_render_plist > "$PLIST.new" && chown root:wheel "$PLIST.new" && chmod 644 "$PLIST.new" && mv -f "$PLIST.new" "$PLIST" || { echo "写入 LaunchDaemon 失败"; exit 2; }
launchctl bootout "system/$LABEL" 2>/dev/null
launchctl bootstrap system "$PLIST" 2>/dev/null
sleep 3
grep -q "状态: 已启用" "$STATUS_FILE" 2>/dev/null || bash "$DIR/killswitch-load.sh"

echo "5/5 结果"
cat "$STATUS_FILE" 2>/dev/null
if [ -n "$PROXY_PORT" ]; then
  IP="$(curl -s --max-time 5 -x "http://$PROXY_HOST:$PROXY_PORT" "$IP_CHECK_URL")"
  echo "经代理访问外网：$(ks_mask_ip "$IP")（如果不通，请确认代理客户端在运行）"
fi
if grep -q "状态: 已启用" "$STATUS_FILE" 2>/dev/null; then
  echo "保护状态：已开启。只放行 $RELAY_IP:${RELAY_PORT}，代理客户端切到别的服务器会断网。"
  exit 0
else
  echo "保护状态：没有开启成功，请查看 $LOG_FILE"
  exit 4
fi
