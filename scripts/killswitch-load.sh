#!/bin/bash
# 由 LaunchDaemon 调用：开机运行一次，之后每 CHECK_INTERVAL 秒运行一次。幂等：
#  - 本 anchor 的拦截规则缺失 -> 重新加载
#  - pf 不是 Enabled（用 pfctl -s info 判断）-> 用 pfctl -E 启用，并记下 token 供关闭时释放
#  - 每次都把状态原子写入 STATUS_FILE（root 所有、所有人可读）
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
ks_load_config || exit 1
[ "$(id -u)" = 0 ] || { echo "需要 root"; exit 1; }
log(){ echo "$(date '+%F %T %Z') $*" >> "$LOG_FILE"; }
ACTION=""
# 系统默认的 /etc/pf.conf 带有 anchor "com.apple/*"；如果主规则集里没有，先重载系统默认规则
if ! /sbin/pfctl -sr 2>/dev/null | grep -q 'com.apple'; then
  /sbin/pfctl -f /etc/pf.conf >> "$LOG_FILE" 2>&1
  ACTION="${ACTION} 重新加载系统pf.conf"
fi
if [ "$(/sbin/pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c 'block return out')" -lt 2 ]; then
  if /sbin/pfctl -a "$ANCHOR" -f "$INSTALL_DIR/killswitch.anchor" >> "$LOG_FILE" 2>&1; then
    ACTION="${ACTION} 加载规则"
  else
    ACTION="${ACTION} 加载规则失败"
  fi
fi
if ! /sbin/pfctl -s info 2>/dev/null | grep -q "Status: Enabled"; then
  TOK="$(/sbin/pfctl -E 2>&1 | awk '/Token/{print $NF}')"
  [ -n "$TOK" ] && echo "$TOK" >> "$TOKEN_FILE"
  ACTION="${ACTION} 启用pf"
fi
PF="$(/sbin/pfctl -s info 2>/dev/null | awk '/Status:/{print $2}')"
N="$(/sbin/pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c .)"
B="$(/sbin/pfctl -a "$ANCHOR" -sr 2>/dev/null | grep -c 'block return out')"
if [ "$PF" = Enabled ] && [ "$B" -ge 2 ]; then S="已启用"; else S="未启用"; fi
{
  echo "状态: $S"
  echo "pf: ${PF:-未知}"
  echo "规则条数: $N"
  echo "UTC时间: $(date -u '+%F %T')"
  echo "本机时间: $(date '+%F %T %Z')"
  echo "epoch: $(date +%s)"
  echo "本次动作:${ACTION:- 无（已是正常状态）}"
} | ks_write_status
[ -n "$ACTION" ] && log "$S pf=$PF rules=$N 动作:$ACTION"
exit 0
