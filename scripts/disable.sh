#!/bin/bash
# 关闭保护（需要 root）：先停掉自动检查（否则它会自己再打开），删除开机项，再撤下规则、释放 pf。
# 文件保留，随时可以再运行 enable.sh。关闭后重启也不会自动开启。
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo bash $0"; exit 1; }
ks_load_config || exit 1
launchctl bootout "system/$LABEL" 2>/dev/null
rm -f "$PLIST"
pfctl -a "$ANCHOR" -F all >/dev/null 2>&1
if [ -f "$TOKEN_FILE" ]; then
  while read -r t; do [ -n "$t" ] && pfctl -X "$t" >/dev/null 2>&1; done < "$TOKEN_FILE"
fi
rm -f "$TOKEN_FILE"
N="$(pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c .)"
{
  echo "状态: 未启用（已手动关闭保护）"
  echo "规则条数: $N"
  echo "UTC时间: $(date -u '+%F %T')"
  echo "本机时间: $(date '+%F %T %Z')"
  echo "epoch: $(date +%s)"
} | ks_write_status
echo "$(date '+%F %T %Z') disabled by user" >> "$LOG_FILE"
if [ "$N" = 0 ] && [ ! -f "$PLIST" ] && ! launchctl print "system/$LABEL" >/dev/null 2>&1; then
  echo "保护状态：已关闭。自动检查也已停止，不会再自己打开；重启后也不会开启。现在不开代理也能直接上网（用的是当前网络的真实 IP）。"
  exit 0
else
  echo "保护状态：关闭没有完全成功（剩余规则数=${N}）"
  exit 4
fi
