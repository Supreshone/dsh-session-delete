#!/bin/bash
# DSH 会话删除补丁 — 一键重放（升级后重打用）
# 用法: ./apply.sh [dsh安装根目录]
#   默认: $(npm root -g)/@deepseek-ai/dsh/node_modules/@deepseek-ai
set -euo pipefail

DEFAULT_ROOT="$(npm root -g 2>/dev/null)/@deepseek-ai/dsh/node_modules/@deepseek-ai"
ROOT="${1:-$DEFAULT_ROOT}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -d "$ROOT/dsh-api-session-controller" ]]; then
  echo "错误: 在 $ROOT 找不到 dsh-api-session-controller——安装路径不对" >&2
  exit 1
fi

marker() { grep -q "$1" "$2" 2>/dev/null; }

apply_one() {
  local marker_re="$1" target="$2" patch_name="$3" required="${4:-yes}"
  if marker "$marker_re" "$ROOT/$target"; then
    echo "[跳过] $target 已是打过状态"
  else
    if patch -s -d "$ROOT" -p1 --forward < "$DIR/patches/$patch_name.patch"; then
      echo "[应用] $target"
    else
      if [[ "$required" == "yes" ]]; then
        echo "$target 打不上——上游版本变了，需要人工核对" >&2; exit 1
      else
        echo "[提示] $target 未打（src 仅参考，不影响运行）"
      fi
    fi
  fi
}

apply_one 'sessionDeleteDirectory'                'dsh-api-session-controller/lib/index.js'                 'dsh-api-session-controller__lib__index.js'
apply_one "'session/delete': {"                  'dsh-api-session-controller/lib/typert.host.js'           'dsh-api-session-controller__lib__typert.host.js'
apply_one "'session/delete': {"                  'dsh-api-session-controller/lib/typert.remote-client.js'  'dsh-api-session-controller__lib__typert.remote-client.js'
apply_one 'session/delete'                        'dsh-api-remotes/lib/client.js'                           'dsh-api-remotes__lib__client.js'
apply_one 'SessionDeleteConfirmDialog'            'dsh-client-ui-workspace/lib/client.js'                   'dsh-client-ui-workspace__lib__client.js'

for loc in zh en ja es fr de ru pt; do
  apply_one 'menu.deleteSession' "dsh-client-ui-workspace/locale/$loc.json" "dsh-client-ui-workspace__locale__$loc.json"
done

# src 镜像（可选，仅供阅读/重建参考；失败不阻塞）
apply_one "Remote('delete')"    'dsh-api-session-controller/src/index.ts'    'dsh-api-session-controller__src__index.ts'    no
apply_one 'sessionDeleteDirectory' 'dsh-api-session-controller/src/commands.ts' 'dsh-api-session-controller__src__commands.ts' no
apply_one 'SessionDeleteRequest' 'dsh-api-session-controller/src/types.ts'    'dsh-api-session-controller__src__types.ts'    no
apply_one 'remote.session'      'dsh-client-ui-workspace/src/client/index.ts' 'dsh-client-ui-workspace__src__client__index.ts' no

echo ""
echo "校验标记:"
marker 'sessionDeleteDirectory' "$ROOT/dsh-api-session-controller/lib/index.js" && echo "  ✓ host delete 实现"
marker "'session/delete': {" "$ROOT/dsh-api-session-controller/lib/typert.host.js" && echo "  ✓ host descriptor"
marker "'session/delete': {" "$ROOT/dsh-api-session-controller/lib/typert.remote-client.js" && echo "  ✓ client descriptor"
marker 'session/delete' "$ROOT/dsh-api-remotes/lib/client.js" && echo "  ✓ api-remotes 方法表"
marker 'SessionDeleteConfirmDialog' "$ROOT/dsh-client-ui-workspace/lib/client.js" && echo "  ✓ 确认弹窗"
marker "'remote.session'" "$ROOT/dsh-client-ui-workspace/lib/client.js" && echo "  ✓ remote.session inject"
(cd "$ROOT/dsh-api-session-controller" && node -e "import('./lib/index.js').then(()=>process.exit(0)).catch(()=>process.exit(1))" 2>/dev/null) && echo "  ✓ index.js 可加载" || echo "  ✗ index.js 加载失败"
node --check "$ROOT/dsh-client-ui-workspace/lib/client.js" 2>/dev/null && echo "  ✓ client.js 语法" || echo "  ✗ client.js 语法错误"
echo ""
echo "完成。重启生效: launchctl kickstart -k gui/501/com.deepseek.harness"
