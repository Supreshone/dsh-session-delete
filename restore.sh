#!/bin/bash
# DSH 会话删除补丁 — 一键还原（把 orig/ 备份拷回安装目录）
# 用法: ./restore.sh [dsh安装根目录]
set -euo pipefail

DEFAULT_ROOT="$(npm root -g 2>/dev/null)/@deepseek-ai/dsh/node_modules/@deepseek-ai"
ROOT="${1:-$DEFAULT_ROOT}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -d "$ROOT/dsh-api-session-controller" ]]; then
  echo "错误: 在 $ROOT 找不到 dsh-api-session-controller——安装路径不对" >&2
  exit 1
fi

cd "$DIR/orig"
restored=0
while IFS= read -r f; do
  rel="${f#./}"
  # api-remotes-client.js.orig 是扁平备份名，特殊映射
  if [[ "$rel" == "api-remotes-client.js.orig" ]]; then
    tgt="dsh-api-remotes/lib/client.js"
  else
    tgt="$rel"
  fi
  cp "$f" "$ROOT/$tgt"
  echo "[还原] $tgt"
  restored=$((restored+1))
done < <(find . -type f)

echo ""
echo "共还原 $restored 个文件。重启生效: launchctl kickstart -k gui/501/com.deepseek.harness"
