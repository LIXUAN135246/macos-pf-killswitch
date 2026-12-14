#!/bin/bash
# 彻底卸载（需要 root）：一步撤销全部改动。sudo bash uninstall.sh
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
[ "$(id -u)" = 0 ] || { echo "请用 sudo 运行：sudo bash $0"; exit 1; }
ks_load_config || exit 1
IDIR="$INSTALL_DIR"
launchctl bootout "system/$LABEL" 2>/dev/null
rm -f "$PLIST"
pfctl -a "$ANCHOR" -F all >/dev/null 2>&1
if [ -f "$TOKEN_FILE" ]; then
  while read -r t; do [ -n "$t" ] && pfctl -X "$t" >/dev/null 2>&1; done < "$TOKEN_FILE"
fi
rm -f "$TOKEN_FILE" "$STATUS_FILE"
cd / || exit 1
rm -rf "$IDIR"
pfctl -f /etc/pf.conf >/dev/null 2>&1
N="$(pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c .)"
if [ "$N" = 0 ] && [ ! -f "$PLIST" ] && [ ! -d "$IDIR" ]; then
  echo "已彻底卸载：规则、自动检查、安装目录、状态文件都已删除，pf 恢复为系统默认。"
  echo "保留：日志 $LOG_FILE 和 enable.sh 备份的 pf 状态（在你的家目录 pf-killswitch-backups 里）。"
  exit 0
else
  echo "卸载没有完全成功（剩余规则数=${N}）"
  exit 4
fi
