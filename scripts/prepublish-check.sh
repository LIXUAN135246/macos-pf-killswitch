#!/bin/bash
# 发布前检查：扫描仓库里有没有不该公开的东西。有命中就以非 0 退出。
#   bash scripts/prepublish-check.sh
# 通用检查：非文档用途的 IPv4 地址、UUID、代理分享链接、私钥标记、疑似密码赋值。
# 个人敏感词：把你自己的 IP、用户名、节点名等（每行一个正则）写进下面任一文件，脚本会逐条检查：
#   环境变量 KS_BANNED_FILE 指向的文件 / scripts/banned.local.txt（已被 .gitignore 忽略）/ 仓库上一级目录的 prepublish-banned.local.txt
# 注意：不要把这个个人敏感词清单提交到仓库里。
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
HITS=0
hit(){ echo "命中 [$1] $2"; HITS=$((HITS+1)); }

SCAN_FILES="$(find . -type f ! -path './.git/*' ! -name '*.zip' ! -name 'config.sh' ! -name 'banned.local.txt' ! -name '.DS_Store' | sort)"

# 1) IPv4 地址：只允许文档保留网段和规则里必需的特殊地址
ALLOW='^(203\.0\.113\.[0-9]+|198\.51\.100\.[0-9]+|192\.0\.2\.[0-9]+|127\.0\.0\.1|0\.0\.0\.0|255\.255\.255\.255|224\.0\.0\.0|224\.0\.0\.251)$'
for f in $SCAN_FILES; do
  grep -noE '([0-9]{1,3}\.){3}[0-9]{1,3}' "$f" 2>/dev/null | while IFS=: read -r ln ip; do
    printf '%s\n' "$ip" | grep -qE "$ALLOW" || echo "$f:$ln:$ip"
  done
done > /tmp/ks-prepub-ip.$$
if [ -s /tmp/ks-prepub-ip.$$ ]; then while read -r l; do hit "IPv4 地址" "$l"; done < /tmp/ks-prepub-ip.$$; fi
rm -f /tmp/ks-prepub-ip.$$

# 2) 其他通用模式
scan(){ # <名称> <正则>
  local f out
  for f in $SCAN_FILES; do
    out="$(grep -nE -e "$2" "$f" 2>/dev/null | head -3)"
    [ -n "$out" ] && while read -r l; do hit "$1" "$f:$l"; done <<EOF
$out
EOF
  done
}
scan "UUID" '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
scan "代理分享链接" '(vless|vmess|ss|ssr|trojan|hysteria2?|tuic|wireguard)://'
scan "私钥标记" '-----BEGIN [A-Z ]*PRIVATE KEY-----|[Pp]rivate[-_ ]?[Kk]ey *[:=] *["'"'"']?[A-Za-z0-9+/_=-]{16,}'
scan "疑似密码赋值" '([Pp]assword|[Pp]asswd|[Ss]ecret|[Pp]sk) *[:=] *["'"'"']?[A-Za-z0-9+/_=-]{8,}'
scan "Reality 参数" '(short-?id|public-?key|publicKey|shortId) *[:=] *["'"'"']?[A-Za-z0-9_-]{6,}'

# 3) 个人敏感词清单
BANNED=""
for c in "${KS_BANNED_FILE:-}" "$ROOT/scripts/banned.local.txt" "$ROOT/../prepublish-banned.local.txt"; do
  if [ -n "$c" ] && [ -f "$c" ]; then BANNED="$c"; break; fi
done
if [ -n "$BANNED" ]; then
  echo "使用个人敏感词清单：${BANNED}（共 $(grep -cvE '^[[:space:]]*(#|$)' "$BANNED") 条）"
  while IFS= read -r pat; do
    case "$pat" in ""|\#*) continue;; esac
    for f in $SCAN_FILES; do
      out="$(grep -niE -e "$pat" "$f" 2>/dev/null | head -2)"
      [ -n "$out" ] && while read -r l; do hit "个人敏感词" "$f:$l"; done <<EOF
$out
EOF
    done
  done < "$BANNED"
else
  echo "提示：没有找到个人敏感词清单（KS_BANNED_FILE / scripts/banned.local.txt），只做了通用检查。强烈建议把你自己的 IP、用户名、节点名写进去再检查一遍。"
fi

# 4) 不该被提交的本地文件
for f in config.sh scripts/banned.local.txt; do
  [ -f "$f" ] && echo "提示：本地存在 ${f}，请确认它被 .gitignore 忽略（git status 里不应出现）。"
done

if [ "$HITS" -gt 0 ]; then
  echo "检查未通过：共 $HITS 处命中。请修正后再公开仓库。"
  exit 1
fi
echo "检查通过：没有发现 IP、UUID、分享链接、私钥或个人敏感词。"
exit 0
