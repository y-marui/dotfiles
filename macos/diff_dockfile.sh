#!/usr/bin/env bash
# diff_dockfile.sh
# dockfile.cache（現在の Dock 状態）と dockfile（管理ファイル）の差分を表示する
#
# 動作:
#   [+cache] /Applications/Foo.app  → Dock にあるが dockfile 未記載 → dots dock sync
#   [-cache] /Applications/Bar.app  → dockfile にあるが Dock 未適用 → dots dock apply
#   ※ dockfile に記載されているが存在しないアプリは無視する（別マシン向け）
#
# 使い方:
#   bash macos/diff_dockfile.sh           # 差分を詳細表示（Dock・Sidebar両方）
#   bash macos/diff_dockfile.sh --summary # 1行サマリーのみ出力（zlogin 用）
#   bash macos/diff_dockfile.sh --dock    # Dock だけの差分を判定（apply_dockfile.sh用）
#   bash macos/diff_dockfile.sh --sidebar # Sidebar だけの差分を判定（apply_dockfile.sh用）
#
# dockfile.cache または dockfile が見つからない場合は終了コード 1 で何も出力しない

set -euo pipefail

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
PRIVATE_DIR="${DOTFILES_DIR}-private"
DOCK_FILE="${PRIVATE_DIR}/macos/dockfile"
DOCK_CACHE="${PRIVATE_DIR}/macos/dockfile.cache"
MODE="full"
case "${1:-}" in
  --summary) MODE="summary" ;;
  --dock) MODE="dock" ;;
  --sidebar) MODE="sidebar" ;;
  "") : ;;
  *) echo "error: unknown option: $1" >&2; exit 1 ;;
esac

if [[ ! -f "$DOCK_CACHE" || ! -f "$DOCK_FILE" ]]; then
  exit 1
fi

MODE="$MODE" DOCK_FILE="$DOCK_FILE" DOCK_CACHE="$DOCK_CACHE" \
python3 << 'PYEOF'
import os, sys
from pathlib import Path
from urllib.parse import quote, unquote

DOCK_FILE  = os.environ['DOCK_FILE']
DOCK_CACHE = os.environ['DOCK_CACHE']
MODE       = os.environ['MODE']

HOME = os.environ['HOME']

def expand_path(p):
    """dockfile の "~" 表記を $HOME に展開する"""
    return HOME + p[1:] if p == '~' or p.startswith('~/') else p

def expand_url(u):
    return 'file://' + quote(HOME) + u[len('file://~'):] if u.startswith('file://~/') else u

def parse_dock_file(path):
    apps    = []
    sidebar = {}
    with open(path, encoding='utf-8') as f:
        for line in f:
            parts = line.rstrip('\n').split('\t')
            if len(parts) < 2:
                continue
            if parts[0] == 'dock':
                apps.append(expand_path(parts[1]))
            elif parts[0] == 'sidebar' and len(parts) >= 3:
                sidebar[parts[1]] = expand_url(parts[2])
    return apps, sidebar

def url_to_path(url):
    return unquote(url).removeprefix('file://').rstrip('/')

dock_apps,    dock_sidebar  = parse_dock_file(DOCK_FILE)
cache_apps,   cache_sidebar = parse_dock_file(DOCK_CACHE)

# ── dock ファイルのエントリを「このマシンに存在するもの」に限定 ────────────────
existing_dock_apps    = [p for p in dock_apps if Path(p).exists()]
existing_dock_sidebar = {n: u for n, u in dock_sidebar.items()
                         if Path(url_to_path(u)).exists()}

# ── 比較 ─────────────────────────────────────────────────────────────────────
# 表示用: 追加・削除された項目を集合で洗い出す
cache_set = set(cache_apps)
dock_set  = set(existing_dock_apps)
only_in_cache = cache_set - dock_set   # Dock にあるが dock 未記載
only_in_dock  = dock_set  - cache_set  # dock にあるが Dock 未適用

cache_sb_names = set(cache_sidebar.keys())
dock_sb_names  = set(existing_dock_sidebar.keys())
only_in_cache_sb = cache_sb_names - dock_sb_names
only_in_dock_sb  = dock_sb_names  - cache_sb_names

# 判定用: 集合が一致していても並び順やURLの変更を見逃さないよう、
# 順序込み・（サイドバーは）URL込みで完全一致比較する
dock_diff    = existing_dock_apps != cache_apps
sidebar_diff = list(existing_dock_sidebar.items()) != list(cache_sidebar.items())

has_diff = dock_diff or sidebar_diff

# ── モード別に判定対象を絞る（--dock/--sidebar は apply_dockfile.sh が
#    Dock・Sidebar を個別にリセットするかどうかの判定に使う） ──────────────────
if MODE == 'dock':
    relevant_diff = dock_diff
elif MODE == 'sidebar':
    relevant_diff = sidebar_diff
else:
    relevant_diff = has_diff

if MODE == 'summary':
    if relevant_diff:
        n = len(only_in_cache) + len(only_in_dock) + len(only_in_cache_sb) + len(only_in_dock_sb)
        n = max(n, 1)  # 並び順・URLだけの差分でも集合上は0件になりうるため最低1件と表示
        print(f'Dock {n} 件の差分あり')
    sys.exit(0)

if not relevant_diff:
    print('No diff: dockfile.cache と dockfile は一致しています。')
    sys.exit(0)

dock_order_only    = dock_diff and not (only_in_cache or only_in_dock)
sidebar_order_only = sidebar_diff and not (only_in_cache_sb or only_in_dock_sb)

if MODE in ('full', 'dock'):
    if only_in_cache:
        print('Dock にあるが dockfile 未記載 (dots dock sync が必要):')
        for p in sorted(only_in_cache):
            print(f'  [+cache]  {p}')
    if only_in_dock:
        print('dockfile にあるが Dock 未適用 (dots dock apply が必要):')
        for p in sorted(only_in_dock):
            print(f'  [-cache]  {p}')
    if dock_order_only:
        print('Dock の並び順が dockfile と異なります (dots dock apply が必要):')
        print(f'  [cache]  {cache_apps}')
        print(f'  [dock ]  {existing_dock_apps}')
if MODE in ('full', 'sidebar'):
    if only_in_cache_sb:
        print('Sidebar にあるが dockfile 未記載 (dots dock sync が必要):')
        for n in sorted(only_in_cache_sb):
            print(f'  [+cache sidebar]  {n}')
    if only_in_dock_sb:
        print('dockfile の Sidebar にあるが未適用 (dots dock apply が必要):')
        for n in sorted(only_in_dock_sb):
            print(f'  [-cache sidebar]  {n}')
    if sidebar_order_only:
        print('Sidebar の並び順または URL が dockfile と異なります (dots dock apply が必要):')
        print(f'  [cache]  {list(cache_sidebar.items())}')
        print(f'  [dock ]  {list(existing_dock_sidebar.items())}')

sys.exit(1)
PYEOF
