#!/bin/bash
# 按 orig/ 目录树重新生成 patches/ 下全部 unified diff
# 用法: bash regen.sh [ROOT]
set -u
DEFAULT_ROOT="$(npm root -g 2>/dev/null)/@deepseek-ai/dsh/node_modules/@deepseek-ai"
ROOT="${1:-$DEFAULT_ROOT}"
DIR="$(cd "$(dirname "$0")" && pwd)"
count=0; stale=0

gen() { # $1=orig文件 $2=live文件 $3=patch名
  local orig="$1" live="$2" name="$3"
  if [[ ! -f "$live" ]]; then echo "!! live 缺失: $live" >&2; return 1; fi
  if diff -q "$orig" "$live" >/dev/null 2>&1; then
    echo "== 无差异,删除过期 patch: $name"; rm -f "$DIR/patches/$name.patch"; ((stale++)); return 0
  fi
  diff -u --label "a/${live#$ROOT/}" --label "b/${live#$ROOT/}" "$orig" "$live" > "$DIR/patches/$name.patch"
  echo "  生成 $name.patch ($(grep -c '^+' "$DIR/patches/$name.patch") 行+)"
  ((count++))
}

# 常规映射: orig/<pkg>/<path> -> ROOT/<pkg>/<path>
cd "$DIR/orig"
find . -type f ! -name '*.orig' | while read -r f; do
  rel="${f#./}"; pkg="${rel%%/*}"; sub="${rel#*/}"
  name="${pkg}__${sub//\//__}"
  gen "$DIR/orig/$rel" "$ROOT/$pkg/$sub" "$name"
done
# 特例: api-remotes-client.js.orig -> dsh-api-remotes/lib/client.js
gen "$DIR/orig/api-remotes-client.js.orig" "$ROOT/dsh-api-remotes/lib/client.js" 'dsh-api-remotes__lib__client.js'
echo "完成"
