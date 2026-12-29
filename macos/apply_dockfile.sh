#!/usr/bin/env bash
# apply_dockfile.sh
# dockfile の内容を Dock・Finder サイドバーに適用する
#
# 動作:
#   1. dotfiles-private/macos/dockfile を読み込む
#   2. dockfile.cache を現在の Dock・Sidebar状態で更新（判定を常に実機基準にする）
#   3. Dock・Finder サイドバーそれぞれについて diff_dockfile.sh で個別に差分判定し、
#      差分がある側だけリセットして再構築する（差分がない側には触れない）
#   4. dockfile.cache を再度更新（適用結果を反映）
#
# 使い方:
#   DOTFILES_DIR=~/dotfiles bash macos/apply_dockfile.sh
#   dots dock apply

set -euo pipefail

DOTFILES_DIR="${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
PRIVATE_DIR="${DOTFILES_DIR}-private"
DOCK_FILE="$PRIVATE_DIR/macos/dockfile"
YELLOW=$'\033[1;33m'
RESET=$'\033[0m'

_mysides() {
  if command -v mysides &>/dev/null; then
    mysides "$@"
  elif command -v uv &>/dev/null; then
    uv run --with pyobjc python3 "$DOTFILES_DIR/macos/mysides.py" "$@"
  else
    printf '%sError: sidebar tool unavailable — install uv: brew install uv%s\n' "$YELLOW" "$RESET" >&2
    return 1
  fi
}

# dockfile の "~" 表記を $HOME に展開する
_expand_path() {
  case "$1" in
    \~ | \~/*) printf '%s' "$HOME${1:1}" ;;
    *) printf '%s' "$1" ;;
  esac
}
_expand_url() {
  case "$1" in
    "file://~/"*)
      printf 'file://%s%s' "$(python3 -c 'import os; from urllib.parse import quote; print(quote(os.environ["HOME"]))')" "${1:8}"
      ;;
    *) printf '%s' "$1" ;;
  esac
}

# ── dock ファイルのチェック ────────────────────────────────────────────────────
if [[ ! -f "$DOCK_FILE" ]]; then
  printf '%sError: dock file not found: %s%s\n' "$YELLOW" "$DOCK_FILE" "$RESET" >&2
  echo "  Run 'dots dock sync' to create dockfile from current dock state." >&2
  exit 1
fi
if [[ ! -s "$DOCK_FILE" ]]; then
  printf '%sError: dock file is empty: %s%s\n' "$YELLOW" "$DOCK_FILE" "$RESET" >&2
  echo "  Run 'dots dock sync' to populate it from current dock state." >&2
  exit 1
fi

# ── 差分判定の前に cache を実機の最新状態へ更新 ──────────────────────────────
# cache が古いままだと、cache 更新後に手動でDock/Sidebarを変更した側の乖離を
# 見逃して誤ってスキップしてしまうため、判定は常に「dockfile vs 現在の実機状態」
# になるよう毎回リフレッシュしてから比較する
export DOTFILES_DIR
bash "$DOTFILES_DIR/macos/update_dockcache.sh"

# ── Dock・Sidebarそれぞれの差分有無を個別判定 ─────────────────────────────────
dock_needs_update=1
sidebar_needs_update=1
if bash "${DOTFILES_DIR}/macos/diff_dockfile.sh" --dock >/dev/null; then
  dock_needs_update=0
fi
if bash "${DOTFILES_DIR}/macos/diff_dockfile.sh" --sidebar >/dev/null; then
  sidebar_needs_update=0
fi

if [[ $dock_needs_update -eq 0 && $sidebar_needs_update -eq 0 ]]; then
  echo "No diff: Dock・Sidebar ともに適用済みです。"
  exit 0
fi

# ── バックアップ（読み取りのみなので常時実施） ─────────────────────────────────
BACKUP_DIR="${HOME}/.dotfiles-backup/$(date +%Y%m%d%H%M%S)"
mkdir -p "$BACKUP_DIR"
dockutil --list 2>/dev/null > "$BACKUP_DIR/dock-apps.txt" || true
_mysides list > "$BACKUP_DIR/dock-sidebar.txt" 2>&1 || \
  printf '%sWarning: sidebar backup failed — continuing without sidebar backup%s\n' "$YELLOW" "$RESET" >&2
echo "  BACKUP  $BACKUP_DIR/dock-apps.txt"

# ── Dock をリセット（差分がある場合のみ） ─────────────────────────────────────
if [[ $dock_needs_update -eq 1 ]]; then
  if command -v dockutil &>/dev/null; then
    if ! dockutil --no-restart --remove all; then
      printf '%sError: dockutil --remove all failed. Aborting to prevent inconsistent Dock state.%s\n' "$YELLOW" "$RESET" >&2
      exit 1
    fi
  else
    printf '%sWarning: dockutil not found. Run: brew install dockutil%s\n' "$YELLOW" "$RESET" >&2
  fi
else
  echo "  SKIP    Dock (差分なし)"
fi

# ── Finder サイドバーをリセット（差分がある場合のみ） ──────────────────────────
if [[ $sidebar_needs_update -eq 1 ]]; then
  if mysides_items=$(_mysides list 2>/dev/null); then
    while IFS= read -r name; do
      [[ -z "$name" ]] && continue
      _mysides remove "$name" 2>/dev/null || \
        printf '%sWarning: sidebar: failed to remove: %s%s\n' "$YELLOW" "$name" "$RESET" >&2
    done < <(awk -F' -> ' '{print $1}' <<< "$mysides_items")
  else
    printf '%sWarning: sidebar tool not available. Skipping sidebar reset.%s\n' "$YELLOW" "$RESET" >&2
  fi
else
  echo "  SKIP    Sidebar (差分なし)"
fi

# ── dock ファイルを1行ずつ適用（差分があった側のみ実際に追加） ─────────────────
while IFS=$'\t' read -r type arg1 arg2; do
  case "$type" in
    dock)
      [[ $dock_needs_update -eq 1 ]] || continue
      arg1=$(_expand_path "$arg1")
      if [[ -e "$arg1" ]]; then
        if [[ -d "$arg1" && "$arg1" != *.app ]]; then
          dockutil --no-restart --add "$arg1" --display stack \
            || printf '%sWarning: dockutil add failed: %s%s\n' "$YELLOW" "$arg1" "$RESET" >&2
        else
          dockutil --no-restart --add "$arg1" \
            || printf '%sWarning: dockutil add failed: %s%s\n' "$YELLOW" "$arg1" "$RESET" >&2
        fi
      else
        printf '%sWarning: skipping (not found): %s%s\n' "$YELLOW" "$arg1" "$RESET" >&2
      fi
      ;;
    sidebar)
      [[ $sidebar_needs_update -eq 1 ]] || continue
      arg2=$(_expand_url "$arg2")
      if ! path=$(python3 -c "
import sys
from urllib.parse import unquote
print(unquote(sys.argv[1]).removeprefix('file://').rstrip('/'))
" "$arg2" 2>/dev/null); then
        printf '%sWarning: skipping sidebar entry (python3 failed to decode URL): %s%s\n' "$YELLOW" "$arg2" "$RESET" >&2
        continue
      fi
      if [[ -e "$path" ]]; then
        _mysides add "$arg1" "$arg2" || \
          printf '%sWarning: sidebar: failed to add: %s%s\n' "$YELLOW" "$arg1" "$RESET" >&2
      else
        printf '%sWarning: skipping (not found): %s (%s)%s\n' "$YELLOW" "$arg1" "$path" "$RESET" >&2
      fi
      ;;
  esac
done < "$DOCK_FILE"

# Dock アプリを変更した場合だけ Dock を再起動する（Sidebarのみの変更では不要）
if [[ $dock_needs_update -eq 1 ]]; then
  killall Dock 2>/dev/null || true
fi

# ── cache を更新（適用結果を反映） ────────────────────────────────────────────
bash "$DOTFILES_DIR/macos/update_dockcache.sh"
echo "Done. dockfile.cache saved to $PRIVATE_DIR/macos/dockfile.cache"
