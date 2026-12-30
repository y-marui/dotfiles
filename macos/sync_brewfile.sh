#!/usr/bin/env bash
# sync_brewfile.sh
# Brewfile.dump（システム実態）と Brewfile（dotfiles管理）のエントリの過不足を解消し、
# Brewfile.local（マシン固有パッケージ）も整合させる
#
# 動作:
#   1. brew bundle dump を1回だけ実行して Brewfile.dump（システム実態）を作る。
#      --yes の確認と書き込みは、同じ dump と同じ時点の Brewfile / Brewfile.local を使う。
#      書き込みは一時ファイルとの入れ替えで行い、入れ替えた時点でどちらかが変更されていれば、
#      両方を元に戻して中止する。同時実行はロックで防ぐ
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

# ── システム実態の dump は1回だけ。--yes の確認と書き込みで同じものを使う ──────
LOCK_DIR="$DOTFILES_DIR/macos/.brewfile-sync.lock"
LOCKED=0
WORK_DIR=""
cleanup() {
  if [[ -n "$WORK_DIR" ]]; then
    rm -f "$WORK_DIR/Brewfile.dump" "$WORK_DIR/Brewfile" "$WORK_DIR/Brewfile.local"
    rmdir "$WORK_DIR"
  fi
  [[ "$LOCKED" -eq 0 ]] || rmdir "$LOCK_DIR"
}
trap cleanup EXIT
if [[ "$DRY_RUN" -eq 0 ]]; then
  if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    echo "error: 別の sync / merge が実行中です。実行していなければ $LOCK_DIR を削除してください" >&2
    exit 1
  fi
  LOCKED=1
fi
WORK_DIR="$(mktemp -d)"
DUMP_FILE="$WORK_DIR/Brewfile.dump"
bash "$DOTFILES_DIR/macos/update_brewcache.sh" "$DUMP_FILE"

# 宣言ファイルもこの時点の内容を控え、確認と書き込みの両方をそこから計算する
cp "$BREWFILE" "$WORK_DIR/Brewfile"
[[ ! -f "$BREWFILE_LOCAL" ]] || cp "$BREWFILE_LOCAL" "$WORK_DIR/Brewfile.local"

# ── Brewfile / Brewfile.local を dump と同期する（DRY_RUN=1 なら表示のみ） ────
run_sync() {
  BREWFILE_DUMP="$DUMP_FILE" SNAPSHOT_DIR="$WORK_DIR" python3 << 'PYEOF'
import ctypes
import os
import re
import shutil
import signal
import sys
import tempfile

BREWFILE       = os.environ['BREWFILE']
BREWFILE_DUMP  = os.environ['BREWFILE_DUMP']
BREWFILE_LOCAL = os.environ['BREWFILE_LOCAL']
SNAPSHOT       = os.path.join(os.environ['SNAPSHOT_DIR'], 'Brewfile')
SNAPSHOT_LOCAL = os.path.join(os.environ['SNAPSHOT_DIR'], 'Brewfile.local')
ADD_ONLY       = os.environ.get('ADD_ONLY') == '1'
DRY_RUN        = os.environ.get('DRY_RUN') == '1'

ENTRY_PAT    = re.compile(r'^(brew|cask|tap|mas|vscode) "([^"]+)"')
# 名前やコメントの中の「id: 数字」を拾わないよう、名前の直後の id: だけを読む
MAS_ID       = re.compile(r'^mas "[^"]*",\s*id:\s*(\d+)')
SECTION_PAT  = re.compile(r'^# ──')
TYPE_ORDER   = {'brew': 0, 'cask': 1, 'tap': 2, 'mas': 3, 'vscode': 4}
UNCLASSIFIED = '# ── 未分類 ────────────────────────────────────────────────────────────────────'


def entry_key(line):
    """エントリの識別子。mas は id: があれば id、それ以外は種類と名前。"""
    m = ENTRY_PAT.match(line)
    if not m:
        return None
    found = MAS_ID.search(line) if m.group(1) == 'mas' else None
    return ('mas-id', found.group(1)) if found else (m.group(1), m.group(2))


def name_of(line):
    return ENTRY_PAT.match(line).group(2)


def read_lines(path):
    # 末尾に改行のない行も、並べ替え後に次の行と連結しないようにする
    try:
        with open(path, encoding='utf-8') as f:
            return [line.rstrip('\n') + '\n' for line in f]
    except FileNotFoundError:
        return None


lines = read_lines(SNAPSHOT)
local_lines = read_lines(SNAPSHOT_LOCAL)

dump_entries = {}  # key -> full line
dump_mas_ids = {}  # name -> [id]
for line in read_lines(BREWFILE_DUMP):
    key = entry_key(line)
    if key is None:
        continue
    dump_entries[key] = line
    if key[0] == 'mas-id':
        dump_mas_ids.setdefault(name_of(line), []).append(key[1])

# ── dump にない mas 行に対応する id を、両ファイルをまとめて決める ────────────
declared = {}  # key -> line
for line in lines + (local_lines or []):
    key = entry_key(line)
    if key is not None:
        declared.setdefault(key, line)

claimed = {key[1] for key in declared if key[0] == 'mas-id' and key in dump_entries}
unresolved = {}  # name -> [key]
for key, line in declared.items():
    if key[0] in ('mas', 'mas-id') and key not in dump_entries:
        unresolved.setdefault(name_of(line), []).append(key)

resolved = {}  # 記載の key -> dump の id（対応が1対1に決まるものだけ）
for name, keys in unresolved.items():
    candidates = [i for i in dump_mas_ids.get(name, []) if i not in claimed]
    if len(keys) == 1 and len(candidates) == 1:
        resolved[keys[0]] = candidates[0]


def reconcile(line, prefix):
    """記載行を (残す行, その key) にする。システムにないエントリは key を None にする。"""
    key = entry_key(line)
    if key in dump_entries:
        return line, key
    if key in resolved:
        new_id = resolved[key]
        new_key = ('mas-id', new_id)
        if key[0] == 'mas':  # id: のない行は dump の行で補完する
            return dump_entries[new_key], new_key
        change = f'mas "{name_of(line)}": id {key[1]} -> {new_id}'
        if ADD_ONLY:
            print(f"[{prefix}differs]{' ' if prefix else '   '}{change} (記載の id を残し、インストール済みの id を別の行に追加)")
            return line, key
        print(f"[{prefix}update]{' ' if prefix else '    '}{change}")
        found = MAS_ID.search(line)
        return line[:found.start(1)] + new_id + line[found.end(1):], new_key
    if key[0] == 'mas' and name_of(line) in dump_mas_ids:
        print(f'[{prefix}ambiguous] mas "{name_of(line)}": id を特定できません。id: を書いてください')
        return line, key
    return line, None


# ── Brewfile：セクション構造を維持しながら処理 ───────────────────────────────
sections = []          # (header, entries)
pre_header_lines = []  # 最初のセクション見出しより前の行
current = pre_header_lines
seen_keys = set()
added = removed = updated = 0

for line in lines:
    if SECTION_PAT.match(line):
        current = []
        sections.append((line, current))
        continue
    if entry_key(line) is None:
        current.append(line)
        continue
    new_line, key = reconcile(line, '')
    if key is None:
        if not ADD_ONLY:
            removed += 1
            print(f'[remove]    {line.rstrip()}')
            continue
        key = entry_key(line)
    if key in seen_keys:
        continue  # 重複: 削除
    seen_keys.add(key)
    updated += new_line != line and entry_key(line)[0] == 'mas-id'
    current.append(new_line)

# ── Brewfile.local：昇格済・システムから削除済のエントリを除く ───────────────
local_output = []
local_keys = set()
local_removed = 0
local_added = 0
for line in local_lines or []:
    if entry_key(line) is None:
        local_output.append(line)
        continue
    new_line, key = reconcile(line, 'local ')
    if key is None and not ADD_ONLY:
        print(f'[local remove] {line.rstrip()} (システムから削除済)')
        local_removed += 1
        continue
    key = key or entry_key(line)
    local_keys.add(key)
    if key in seen_keys:
        print(f'[local remove] {line.rstrip()} (Brewfile に昇格済)')
        local_removed += 1
        continue
    local_output.append(new_line)
    # merge で記載の id を残した行には、インストール済みの id の行を続けて足す
    installed = ('mas-id', resolved.get(key))
    if installed in dump_entries and installed not in local_keys:
        local_keys.add(installed)
        local_output.append(dump_entries[installed])
        local_added += 1
        print(f'[local add] {dump_entries[installed].rstrip()}')

# ── Brewfile にないエントリを 未分類 セクションへ追加 ─────────────────────────
# Brewfile.local にあるものは除く
used = seen_keys | local_keys
new_entries = [line for key, line in dump_entries.items() if key not in used]
if new_entries:
    unclassified = next((e for h, e in sections if '未分類' in h), None)
    if unclassified is None:
        unclassified = []
        sections.append((UNCLASSIFIED + '\n', unclassified))
    for line in new_entries:
        unclassified.append(line)
        added += 1
        print(f'[add]       {line.rstrip()}')


# ── 各セクション内をソート ────────────────────────────────────────────────────
def sort_key(line):
    m = ENTRY_PAT.match(line)
    return (TYPE_ORDER.get(m.group(1), 9), m.group(2).lower())


def sort_section(entries):
    entry_lines = sorted((l for l in entries if ENTRY_PAT.match(l)), key=sort_key)
    other_lines = [l for l in entries if not ENTRY_PAT.match(l) and l.strip()]
    result = entry_lines + other_lines
    if result:
        result.append('\n')
    return result


# ── 書き戻し ─────────────────────────────────────────────────────────────────
CHANGED = ('error: 実行中に Brewfile / Brewfile.local が変更されたため、'
           '何も書かずに中止しました。もう一度実行してください')
PARTIAL = ('error: 実行中に Brewfile / Brewfile.local が変更され、一部を元に戻せませんでした。'
           '上の warning のファイルを確認してください')


def content_of(path):
    try:
        with open(path, 'rb') as f:
            return f.read()
    except FileNotFoundError:
        return None


def render(content):
    # 末尾の余分な空行をすべて除去
    while content and content[-1] == '\n':
        content.pop()
    return ''.join(content).encode('utf-8')


output = pre_header_lines
for header, entries in sections:
    output.append(header)
    output.extend(sort_section(entries))


def exchange(a, b):
    """2つのファイルを一度に入れ替える（どちらのパスも途中でなくならない）。"""
    libc = ctypes.CDLL(None, use_errno=True)
    a, b = os.fsencode(a), os.fsencode(b)
    if sys.platform == 'darwin':
        failed = libc.renamex_np(a, b, 2)  # RENAME_SWAP
    else:
        failed = libc.renameat2(-100, a, -100, b, 2)  # AT_FDCWD, RENAME_EXCHANGE
    if failed:
        raise OSError(ctypes.get_errno(), 'ファイルを入れ替えられません', os.fsdecode(b))


def publish(targets):
    """[(path, 読んだ時点の内容, 新しい内容)] を書く。途中で保存されていれば全部を元に戻して中止する。

    入れ替えで手元に来たファイルが、書き込む瞬間まで path にあった内容になる。
    それが読んだ時点と違えば、直前に保存されている。
    """
    staged = []
    swapped = []
    kept = set()  # 元に戻せなかったファイルの退避先。消さない
    try:
        for path, old, new in targets:
            if old == new:
                continue
            path = os.path.realpath(path)
            fd, tmp = tempfile.mkstemp(prefix=os.path.basename(path) + '.sync-',
                                       dir=os.path.dirname(path))
            staged.append((path, tmp, old, new))
            with open(fd, 'wb') as f:
                f.write(new)
            shutil.copymode(path, tmp)
        for path, tmp, old, new in staged:
            exchange(tmp, path)
            swapped.append((path, tmp, new))
            if content_of(tmp) != old:
                raise SystemExit(CHANGED)
        # 書き換えないファイル（元から無いものを含む）への保存も、結果が古くなるので中止する
        for path, old, new in targets:
            if old == new and content_of(path) != old:
                raise SystemExit(CHANGED)
    except BaseException:
        for path, tmp, new in swapped:
            try:
                exchange(tmp, path)
                if content_of(tmp) == new:
                    continue
                exchange(tmp, path)  # 戻すまでの間にも保存された: 新しいほうを path に残す
            except OSError:  # path が消された等。残りのファイルは引き続き戻す
                pass
            kept.add(tmp)
            print(f'warning: {path} は元に戻せませんでした。もう一方の内容を {tmp} に残しました',
                  file=sys.stderr)
        if kept:
            raise SystemExit(PARTIAL)
        raise
    finally:
        for path, tmp, old, new in staged:
            if tmp in kept:
                continue
            if content_of(tmp) in (old, new):
                os.remove(tmp)
            else:
                print(f'warning: {path} に保存された内容を {tmp} に残しました', file=sys.stderr)


if not DRY_RUN:
    if (content_of(BREWFILE) != content_of(SNAPSHOT)
            or content_of(BREWFILE_LOCAL) != content_of(SNAPSHOT_LOCAL)):
        raise SystemExit(CHANGED)
    targets = [(BREWFILE, content_of(SNAPSHOT), render(output)),
               (BREWFILE_LOCAL, content_of(SNAPSHOT_LOCAL),
                None if local_lines is None else render(local_output))]
    # 書き戻しの途中で終わると片方だけが更新されるので、Ctrl-C と終了シグナルは受け付けない
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, signal.SIG_IGN)
    publish(targets)

suffix = ' (dry-run: 変更していません)' if DRY_RUN else ''
label = 'merged' if ADD_ONLY else 'synced'
if updated:
    label += f' (~{updated} updated)'
print(f'\nBrewfile {label}: +{added} added / -{removed} removed{suffix}')

if local_lines is not None:
    print(f'Brewfile.local {"merged" if ADD_ONLY else "synced"}: '
          f'+{local_added} added / -{local_removed} removed{suffix}')
PYEOF
}

# ── 削除・id の置き換えを伴う sync は --yes が必要（先に --dry-run で確認する） ──
# システムから削除済みのエントリを Brewfile / Brewfile.local から外すのが「削除」。
# Brewfile.local から Brewfile への昇格に伴う重複除去はデータを失わないので対象外。
if [[ "$ADD_ONLY" -eq 0 && "$DRY_RUN" -eq 0 && "$YES" -eq 0 ]]; then
  planned="$(DRY_RUN=1 run_sync)"
  removals="$(printf '%s\n' "$planned" \
    | grep -E '^\[remove\]|^\[local remove\].*システムから削除済|^\[(local )?update\]' || true)"
  if [[ -n "$removals" ]]; then
    printf '%s\n' "$removals"
    echo "error: Brewfile / Brewfile.local で上記の削除・id の置き換えをします。実行するには --yes を付けてください" >&2
    echo "  （削除せず追加だけ行う場合は dots brew merge）" >&2
    exit 2
  fi
fi

if [[ "$DRY_RUN" -eq 0 ]]; then
  cp "$DUMP_FILE" "$BREWFILE_CACHE"
  echo "Brewfile.cache updated."
fi
run_sync
