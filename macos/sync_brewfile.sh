#!/usr/bin/env bash
# sync_brewfile.sh
# Brewfile.dump（システム実態）と Brewfile（dotfiles管理）のエントリの過不足を解消し、
# Brewfile.local（マシン固有パッケージ）も整合させる
#
# 動作:
#   1. brew bundle dump で Brewfile.dump を最新化（システム実態）
#   2. Brewfile.dump にないエントリを Brewfile から削除
#   3. Brewfile.dump にあって Brewfile にないエントリを 未分類 セクションに追加
#      両方にあるエントリは Brewfile の行を変えない（手書きのオプションを保持する）。
#      mas は名前で照合する。同名で id: が違う場合は古い id と新しい id を表示し、
#      sync は --yes があるときだけ置き換え、merge は記載の id を残す。
#      id: のない mas 行は dump の行で補完する（いずれも Brewfile.local も同じ）。
#      tap も他のエントリと同じ扱い
#   4. 全セクションのエントリをアルファベット順にソート
#   5. 重複除去
#   6. Brewfile.local を整合：
#      - システムから削除されたエントリを除去（Brewfile.dump にない）
#      - Brewfile に昇格したエントリを除去（重複防止）
#
# --add-only（dots brew merge）:
#   システムに存在しない既存エントリを削除せず、追加・重複除去・ソートのみ行う。
#   Brewfile.local も「システムから削除済」の除去をしない（昇格済の重複除去は行う）
#
# --dry-run:
#   Brewfile / Brewfile.local / Brewfile.cache のいずれも書き換えず、変更予定だけを表示する
# --yes:
#   Brewfile / Brewfile.local から項目を削除するか mas の id を置き換える場合に必要
#   （どちらもなければ不要）。--add-only はどちらもしないので不要
#
# 使い方:
#   DOTFILES_DIR=~/dotfiles bash sync_brewfile.sh [--add-only] [--dry-run] [--yes]
#
# brew のラッパー関数から自動呼び出しする場合は .zshrc に以下を追加:
#   brew() {
#     command brew "$@"
#     case "$1" in
#       install|uninstall|tap|untap|upgrade)
#         bash "$DOTFILES_DIR/macos/sync_brewfile.sh"
#         ;;
#     esac
#   }

set -euo pipefail

ADD_ONLY=0
DRY_RUN=0
YES=0
while (( $# > 0 )); do
  case "$1" in
    --add-only) ADD_ONLY=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --yes) YES=1 ;;
    *) echo "usage: sync_brewfile.sh [--add-only] [--dry-run] [--yes]" >&2; exit 2 ;;
  esac
  shift
done
export ADD_ONLY DRY_RUN

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
export BREWFILE="$DOTFILES_DIR/macos/Brewfile"
export BREWFILE_CACHE="$DOTFILES_DIR/macos/Brewfile.cache"
export BREWFILE_LOCAL="$DOTFILES_DIR/macos/Brewfile.local"

# ── 削除・id の置き換えを伴う sync は --yes が必要（先に --dry-run で確認する） ──
# システムから削除済みのエントリを Brewfile / Brewfile.local から外すのが「削除」。
# Brewfile.local から Brewfile への昇格に伴う重複除去はデータを失わないので対象外。
if [[ "$ADD_ONLY" -eq 0 && "$DRY_RUN" -eq 0 && "$YES" -eq 0 ]]; then
  planned="$(bash "$0" --dry-run)"
  removals="$(printf '%s\n' "$planned" \
    | grep -E '^\[remove\]|^\[local remove\].*システムから削除済|^\[(local )?update\]' || true)"
  if [[ -n "$removals" ]]; then
    printf '%s\n' "$removals"
    echo "error: Brewfile / Brewfile.local で上記の削除・id の置き換えをします。実行するには --yes を付けてください" >&2
    echo "  （削除せず追加だけ行う場合は dots brew merge）" >&2
    exit 2
  fi
fi

# ── Brewfile.cache を最新状態に更新（--dry-run では一時ファイルへ） ───────────
if [[ "$DRY_RUN" -eq 1 ]]; then
  BREWFILE_CACHE="$(mktemp)"
  export BREWFILE_CACHE
  trap 'rm -f "$BREWFILE_CACHE"' EXIT
  brew bundle dump --force --file="$BREWFILE_CACHE"
else
  bash "$DOTFILES_DIR/macos/update_brewcache.sh"
fi

# ── Brewfile を Brewfile.cache と同期 ──────────────────────────────────────────
python3 << 'PYEOF'
import re, os, sys

BREWFILE       = os.environ['BREWFILE']
BREWFILE_CACHE = os.environ['BREWFILE_CACHE']
ADD_ONLY       = os.environ.get('ADD_ONLY') == '1'
DRY_RUN        = os.environ.get('DRY_RUN') == '1'

ENTRY_PAT    = re.compile(r'^(brew|cask|tap|mas|vscode) "([^"]+)"')
SECTION_PAT  = re.compile(r'^# ──')
TYPE_ORDER   = {'brew': 0, 'cask': 1, 'tap': 2, 'mas': 3, 'vscode': 4}
UNCLASSIFIED = '# ── 未分類 ────────────────────────────────────────────────────────────────────'

def sort_key(line):
    m = ENTRY_PAT.match(line)
    return (TYPE_ORDER.get(m.group(1), 9), m.group(2).lower())

# ── Brewfile.cache のエントリを収集 ──────────────────────────────────────────
dump_entries = {}  # key -> full line
with open(BREWFILE_CACHE, encoding='utf-8') as f:
    for line in f:
        m = ENTRY_PAT.match(line)
        if m:
            dump_entries[f'{m.group(1)}|{m.group(2)}'] = line

# ── Brewfile を走査：既存エントリのうち cache にあるものだけ残す ─────────────
with open(BREWFILE, encoding='utf-8') as f:
    # 末尾に改行のない行も、並べ替え後に次の行と連結しないようにする
    lines = [line.rstrip('\n') + '\n' for line in f]

# セクション構造を維持しながら処理
Section = list  # [(header_line, [entry_lines])]

sections = []          # (header, entries)
current_header = None
current_entries = []
pre_header_lines = []  # セクション前のコメント・空行

seen_keys = set()
added = removed = updated = 0

# mas は同名のアプリがあり得るので、dump の id は名前ごとにすべて控える
MAS_ID = re.compile(r'\bid:\s*(\d+)')
dump_mas_ids = {}
with open(BREWFILE_CACHE, encoding='utf-8') as f:
    for line in f:
        m = ENTRY_PAT.match(line)
        found = MAS_ID.search(line)
        if m and m.group(1) == 'mas' and found:
            dump_mas_ids.setdefault(f'mas|{m.group(2)}', []).append(found.group(1))

def flush_section():
    if current_header is not None:
        sections.append((current_header, list(current_entries)))

i = 0
while i < len(lines):
    line = lines[i]
    if SECTION_PAT.match(line):
        flush_section()
        current_header = line
        current_entries = []
    elif ENTRY_PAT.match(line):
        m = ENTRY_PAT.match(line)
        key = f'{m.group(1)}|{m.group(2)}'
        if key in seen_keys:
            # 重複: 削除
            pass
        elif key in dump_entries or ADD_ONLY:
            seen_keys.add(key)
            if m.group(1) == 'mas' and key in dump_mas_ids:
                found = MAS_ID.search(line)
                new_id = dump_mas_ids[key][-1]
                if found is None:
                    line = dump_entries[key]
                elif found.group(1) not in dump_mas_ids[key]:
                    change = f'mas "{m.group(2)}": id {found.group(1)} -> {new_id}'
                    if ADD_ONLY:
                        print(f'[differs]   {change} (記載の id を維持)')
                    else:
                        print(f'[update]    {change}')
                        line = line[:found.start(1)] + new_id + line[found.end(1):]
                        updated += 1
            # 最初のセクション見出しより前の行（tap など）は、その位置に残す
            (pre_header_lines if current_header is None else current_entries).append(line)
        else:
            removed += 1
            print(f'[remove]    {line.rstrip()}')
    else:
        if current_header is None:
            pre_header_lines.append(line)
        else:
            current_entries.append(line)
    i += 1

flush_section()

# ── Brewfile.local のキーを収集（存在する場合）────────────────────────────────
# Brewfile.local のパッケージは Brewfile に自動昇格させない
local_keys = set()
try:
    with open(os.environ['BREWFILE_LOCAL'], encoding='utf-8') as f:
        for line in f:
            m = ENTRY_PAT.match(line)
            if m:
                local_keys.add(f'{m.group(1)}|{m.group(2)}')
except FileNotFoundError:
    pass

# ── Brewfile にないエントリを 未分類 セクションへ追加 ─────────────────────────
# ただし Brewfile.local にあるものは除外（そちらで管理するため）
new_entries = [line for key, line in dump_entries.items()
               if key not in seen_keys and key not in local_keys]
if new_entries:
    # 未分類セクションを探す
    unc_idx = next((i for i, (h, _) in enumerate(sections)
                    if '未分類' in h), None)
    if unc_idx is None:
        sections.append((UNCLASSIFIED + '\n', []))
        unc_idx = len(sections) - 1
    for line in new_entries:
        sections[unc_idx][1].append(line)
        added += 1
        print(f'[add]       {line.rstrip()}')

# ── 各セクション内をソート ────────────────────────────────────────────────────
def sort_section(entries):
    entry_lines = [l for l in entries if ENTRY_PAT.match(l)]
    other_lines = [l for l in entries if not ENTRY_PAT.match(l) and l.strip()]
    entry_lines.sort(key=sort_key)
    result = entry_lines + other_lines
    if result:
        result.append('\n')
    return result

# ── 書き戻し ─────────────────────────────────────────────────────────────────
output = pre_header_lines
for header, entries in sections:
    output.append(header)
    output.extend(sort_section(entries))

# 末尾の余分な空行をすべて除去
while output and output[-1] == '\n':
    output.pop()

if not DRY_RUN:
    with open(BREWFILE, 'w', encoding='utf-8') as f:
        f.writelines(output)

label = "merged" if ADD_ONLY else "synced"
if updated:
    label += f' (~{updated} updated)'
print(f'\nBrewfile {label}: +{added} added / -{removed} removed' + (' (dry-run: 変更していません)' if DRY_RUN else ''))
PYEOF

# ── Brewfile.local を整合（存在する場合のみ） ─────────────────────────────────
if [[ -f "$BREWFILE_LOCAL" ]]; then
  python3 << 'PYEOF'
import re, os

BREWFILE        = os.environ['BREWFILE']
BREWFILE_CACHE  = os.environ['BREWFILE_CACHE']
BREWFILE_LOCAL  = os.environ['BREWFILE_LOCAL']
ADD_ONLY        = os.environ.get('ADD_ONLY') == '1'
DRY_RUN         = os.environ.get('DRY_RUN') == '1'

ENTRY_PAT = re.compile(r'^(brew|cask|tap|mas|vscode) "([^"]+)"')

def load_entries(path):
    entries = {}  # key -> full line
    try:
        with open(path, encoding='utf-8') as f:
            for line in f:
                m = ENTRY_PAT.match(line)
                if m:
                    entries[f'{m.group(1)}|{m.group(2)}'] = line
    except FileNotFoundError:
        pass
    return entries

dump_entries = load_entries(BREWFILE_CACHE)
main_keys = load_entries(BREWFILE)

MAS_ID = re.compile(r'\bid:\s*(\d+)')
dump_mas_ids = {}
with open(BREWFILE_CACHE, encoding='utf-8') as f:
    for line in f:
        m = ENTRY_PAT.match(line)
        found = MAS_ID.search(line)
        if m and m.group(1) == 'mas' and found:
            dump_mas_ids.setdefault(f'mas|{m.group(2)}', []).append(found.group(1))

with open(BREWFILE_LOCAL, encoding='utf-8') as f:
    lines = f.readlines()

new_lines = []
removed = 0
for line in lines:
    m = ENTRY_PAT.match(line)
    if not m:
        new_lines.append(line)
        continue
    key = f'{m.group(1)}|{m.group(2)}'
    if key not in dump_entries and not ADD_ONLY:
        print(f'[local remove] {line.rstrip()} (システムから削除済)')
        removed += 1
    elif key in main_keys:
        print(f'[local remove] {line.rstrip()} (Brewfile に昇格済)')
        removed += 1
    else:
        # mas の id の扱いは Brewfile と同じ
        if m.group(1) == 'mas' and key in dump_mas_ids:
            found = MAS_ID.search(line)
            new_id = dump_mas_ids[key][-1]
            if found is None:
                line = dump_entries[key]
            elif found.group(1) not in dump_mas_ids[key]:
                change = f'mas "{m.group(2)}": id {found.group(1)} -> {new_id}'
                if ADD_ONLY:
                    print(f'[local differs] {change} (記載の id を維持)')
                else:
                    print(f'[local update] {change}')
                    line = line[:found.start(1)] + new_id + line[found.end(1):]
        new_lines.append(line)

# 末尾の余分な空行をすべて除去
while new_lines and new_lines[-1] == '\n':
    new_lines.pop()

if not DRY_RUN:
    with open(BREWFILE_LOCAL, 'w', encoding='utf-8') as f:
        f.writelines(new_lines)

print(f'Brewfile.local synced: -{removed} removed' + (' (dry-run: 変更していません)' if DRY_RUN else ''))
PYEOF
fi
