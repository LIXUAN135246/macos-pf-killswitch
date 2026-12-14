#!/bin/bash
# 根据 config.sh 生成 pf 规则并输出到屏幕（不加载、不需要 root）。
#   bash scripts/generate-anchor.sh                      # 用 config.sh
#   KS_CONFIG=config.example.sh bash scripts/generate-anchor.sh
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
ks_load_config || exit 1
ks_validate_config || exit 1
ks_render_anchor
