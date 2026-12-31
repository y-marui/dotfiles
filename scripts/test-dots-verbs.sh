#!/usr/bin/env bash
# dots の動詞契約（bin/unix/_dots-verbs.sh のテーブル、N/A・未実装・オプションゲート、
# npm / pipx の apply・prune・sync・merge の --dry-run・--no-prune・--yes、
# brew の sync・merge・prune、dock の sync・merge、shortcuts の適用計画、diff --exit-code、
# copilot の MCP 比較）の回帰テスト。
#
# dots 本体と各ドメインのスクリプトを一時ディレクトリへコピーし、npm・pipx・brew・dockutil・
# mysides・copilot コマンドはスタブに差し替えて検証する。実環境のパッケージ・宣言ファイル・
# ~/.dotfiles-backup には一切影響しない。ネットワークアクセスも行わない。
set -euo pipefail

# 実環境の DOTFILES_DIR を引き継ぐと、コピーではなく実リポジトリのキャッシュを書き換えてしまう
unset DOTFILES_DIR

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
FAILURES=0

trap 'rm -rf "$WORK"' EXIT

ROOT="$WORK/dotfiles"
STUBS="$WORK/stubs"
STATE="$WORK/state"
export HOME="$WORK/home"
export STATE
PRIVATE="$ROOT-private"
mkdir -p "$ROOT/bin/unix" "$ROOT/npm" "$ROOT/pipx" "$ROOT/macos" "$PRIVATE/macos" "$ROOT/scripts" "$STUBS" "$STATE" "$HOME"
cp "$REPO/bin/unix/dots" "$REPO/bin/unix/_dots-verbs.sh" "$ROOT/bin/unix/"
cp "$REPO"/npm/*.sh "$ROOT/npm/"
cp "$REPO"/pipx/*.sh "$ROOT/pipx/"
cp "$REPO/scripts/host-role.sh" "$ROOT/scripts/"
cp "$REPO"/macos/*.sh "$REPO"/macos/*.py "$ROOT/macos/"
export PATH="$STUBS:$PATH"
DOTS="$ROOT/bin/unix/dots"

# ── スタブ: 状態は $STATE/<tool> の1行1パッケージ ────────────────────────────
cat > "$STUBS/npm" <<'STUB'
#!/usr/bin/env bash
f="$STATE/npm"; touch "$f"
case "$1" in
  list)
    printf '{"dependencies":{"npm":{}'
    while IFS= read -r p; do [[ -n "$p" ]] && printf ',"%s":{}' "$p"; done < "$f"
    printf '}}\n' ;;
  install) printf '%s\n' "$3" >> "$f" ;;
  uninstall) grep -vxF "$3" "$f" > "$f.tmp" || true; mv "$f.tmp" "$f" ;;
esac
STUB
cat > "$STUBS/pipx" <<'STUB'
#!/usr/bin/env bash
f="$STATE/pipx"; touch "$f"
case "$1" in
  list)
    printf '{"venvs":{'
    first=1
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      [[ $first -eq 1 ]] || printf ','
      first=0
      printf '"%s":{}' "$p"
    done < "$f"
    printf '}}\n' ;;
  install) printf '%s\n' "$2" >> "$f" ;;
  uninstall) grep -vxF "$2" "$f" > "$f.tmp" || true; mv "$f.tmp" "$f" ;;
esac
STUB
# brew: `bundle dump` は $STATE/brew_dump を書き出し、`bundle cleanup` / `install` は呼び出しを記録する
cat > "$STUBS/brew" <<'STUB'
#!/usr/bin/env bash
case "$1 ${2:-}" in
  "bundle dump")
    for a in "$@"; do case "$a" in --file=*) f="${a#--file=}" ;; esac; done
    cp "$STATE/brew_dump" "$f" ;;
  "bundle cleanup") echo "cleanup $*" >> "$STATE/brew_calls" ;;
  "bundle install") echo "install $*" >> "$STATE/brew_calls" ;;
  "list --pinned") : ;;
esac
STUB
# dockutil / mysides: 現在の Dock・サイドバーを $STATE から返す
# brew prune が実機の App Store を照会しないようにする。
cat > "$STUBS/mas" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == list ]]
STUB
chmod +x "$STUBS/mas"
cat > "$STUBS/dockutil" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == "--list" ]] || exit 0
while IFS= read -r p; do
  [[ -n "$p" ]] && printf '%s\tfile://%s/\tpersistentApps\t/x\n' "$(basename "$p")" "$p"
done < "$STATE/dock"
STUB
cat > "$STUBS/mysides" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == "list" ]] || exit 0
cat "$STATE/sidebar"
STUB
chmod +x "$STUBS/npm" "$STUBS/pipx" "$STUBS/brew" "$STUBS/dockutil" "$STUBS/mysides"

check() {
  local desc="$1"
  shift
  if "$@"; then
    echo "  ok   - $desc"
  else
    echo "  FAIL - $desc" >&2
    FAILURES=$((FAILURES + 1))
  fi
}

contains() { [[ "$1" == *"$2"* ]]; }
not_contains() { [[ "$1" != *"$2"* ]]; }
eq() { [[ "$1" == "$2" ]]; }
section() { echo; echo "== $1 =="; }

# dots を実行して標準出力・標準エラー・終了コードを OUT / ERR / RC に入れる
run_dots() {
  local o="$WORK/out" e="$WORK/err"
  RC=0
  bash "$DOTS" "$@" >"$o" 2>"$e" || RC=$?
  OUT="$(cat "$o")"
  ERR="$(cat "$e")"
}

section "dots check --last"
export DOTS_CHECK_CACHE_DIR="$WORK/check cache"
run_dots check --last
check "記録なし" eq "$RC" 2
check "キャッシュを作らない" test ! -e "$DOTS_CHECK_CACHE_DIR"
mkdir "$DOTS_CHECK_CACHE_DIR"
state_file="$DOTS_CHECK_CACHE_DIR/check-state"
summary_file="$DOTS_CHECK_CACHE_DIR/check-summary"
printf 'clean\n' > "$state_file"
: > "$summary_file"
TZ=UTC touch -t 202601020304.05 "$state_file"
TZ=UTC run_dots check --last
check "正常" eq "$RC" 0
check "前回の日時と状態" eq "$OUT" $'最終記録: 2026-01-02 03:04:05 +0000\n状態: clean'
check "記録日時を保持" eq "$(TZ=UTC date -r "$state_file" '+%Y%m%d%H%M%S')" 20260102030405
printf 'first\nsecond\n' > "$summary_file"
run_dots check --last
check "状態と要約の不一致" eq "$RC" 2
for saved in warning error; do
  printf '%s\n' "$saved" > "$state_file"
  run_dots check --last
  check "$saved の終了コード" eq "$RC" 1
  check "$saved の要約を全行表示" contains "$OUT" "状態: $saved"$'\nfirst\nsecond'
done
run_dots check --verbose --last
check "詳細と前回の同時指定を拒否" contains "$ERR" "併用"
check "要約を保持" eq "$(cat "$summary_file")" $'first\nsecond'
check "再検査による digest を作らない" test ! -e "$DOTS_CHECK_CACHE_DIR/check-digest"
unset DOTS_CHECK_CACHE_DIR

# ── テーブル ──────────────────────────────────────────────────────────────────
section "動詞テーブル（dots verbs / help）"
run_dots verbs
check "dots verbs が成功する" eq "$RC" 0
check "66行（11ドメイン×6動詞）" eq "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" 66
check "未知の状態を含まない" eq "$(printf '%s\n' "$OUT" | awk -F'\t' '$3!="ok" && $3!="na" && $3!="todo"' | wc -l | tr -d ' ')" 0
check "npm は全動詞が ok" eq "$(printf '%s\n' "$OUT" | awk -F'\t' '$1=="npm" && $3=="ok"' | wc -l | tr -d ' ')" 6
check "na の行には理由がある" eq "$(printf '%s\n' "$OUT" | awk -F'\t' '$3=="na" && $4==""' | wc -l | tr -d ' ')" 0
run_dots npm help
check "dots npm help が成功する" eq "$RC" 0
check "dots npm help に prune が載る" contains "$OUT" "prune"
run_dots dock help
check "dots dock help に N/A と未実装が載る" contains "$OUT" "N/A"
run_dots help
check "dots help が成功し verbs を案内する" contains "$OUT" "dots verbs"

# ── N/A・未実装・ゲート ───────────────────────────────────────────────────────
section "N/A・未実装・オプションゲート"
run_dots claude sync
check "N/A は終了コード0" eq "$RC" 0
check "N/A は標準エラーに理由を出す" contains "$ERR" "N/A: dots claude sync"
check "N/A は標準出力に何も出さない" eq "$OUT" ""
run_dots ghq cache
check "ghq cache は N/A" contains "$ERR" "N/A: dots ghq cache"
# 実テーブルには todo（未実装）が残っていないため、テーブルを差し替えてゲートの分岐を検証する
ERR="$(bash -c 'source "$1"; _dots_domain_spec() { echo "apply=todo diff=ok sync=ok merge=ok prune=ok cache=ok"; }; _dots_gate demo apply' _ "$ROOT/bin/unix/_dots-verbs.sh" 2>&1 >/dev/null)" && RC=0 || RC=$?
check "未実装はエラー" eq "$RC" 1
check "未実装のメッセージ" contains "$ERR" "未実装"
run_dots npm bogus
check "未知の動詞はエラー" eq "$RC" 1
check "未知の動詞のメッセージ" contains "$ERR" "unknown npm action: bogus"
run_dots npm
check "動詞なしは usage エラー" eq "$RC" 1
run_dots dock apply --yes
check "受け付けないオプションはエラー" eq "$RC" 1
check "受け付けないオプションのメッセージ" contains "$ERR" "--yes を受け付けません"
run_dots dock prune
check "dock prune は N/A" contains "$ERR" "N/A: dots dock prune"
run_dots brew apply --exit-code
check "apply は --exit-code を受け付けない" eq "$RC" 1
run_dots claude diff --summary
check "ai の diff は --summary を受け付けない" eq "$RC" 1
run_dots ghq apply --yes
check "ghq apply は --yes を受け付けない" eq "$RC" 1
run_dots ghq sync --no-prune
check "ghq sync は --no-prune を受け付けない" eq "$RC" 1
run_dots ghq diff --dry-run
check "diff は --dry-run を受け付けない" eq "$RC" 1
run_dots ghq help
check "ghq help に prune が載る" contains "$OUT" "prune"
run_dots npm merge --yes
check "merge は --yes を受け付けない" eq "$RC" 1
run_dots npm prune --no-prune
check "prune は --no-prune を受け付けない" eq "$RC" 1

# ── npm / pipx の契約（同じテストを両方に流す） ───────────────────────────────
declared_file() { printf '%s/%s/%sfile' "$ROOT" "$1" "$1"; }
state_of() { sort "$STATE/$1" | tr '\n' ' ' | sed 's/ $//'; }
set_state() { local t="$1"; shift; : > "$STATE/$t"; local p; for p in "$@"; do echo "$p" >> "$STATE/$t"; done; }
set_declared() { local t="$1"; shift; { echo "# ${t}file"; local p; for p in "$@"; do echo "$p"; done; } > "$(declared_file "$t")"; }
backup_count() { find "$HOME/.dotfiles-backup" -name "$1-removed.txt" 2>/dev/null | wc -l | tr -d ' '; }
reset_backups() { rm -rf "$HOME/.dotfiles-backup"; }

for tool in npm pipx; do
  section "$tool: apply / prune"
  reset_backups
  set_declared "$tool" a b
  set_state "$tool" a x

  run_dots "$tool" apply --dry-run
  check "apply --dry-run は成功する" eq "$RC" 0
  check "apply --dry-run は追加予定を表示する" contains "$OUT" "[dry-run] install  b"
  check "apply --dry-run は削除予定を表示する" contains "$OUT" "[dry-run] uninstall  x"
  check "apply --dry-run は状態を変えない" eq "$(state_of "$tool")" "a x"
  check "apply --dry-run はバックアップを作らない" eq "$(backup_count "$tool")" 0
  check "apply --dry-run はキャッシュを書かない" test ! -e "$ROOT/$tool/${tool}file.cache"

  run_dots "$tool" apply --no-prune
  check "apply --no-prune は成功する" eq "$RC" 0
  check "apply --no-prune は追加する" eq "$(state_of "$tool")" "a b x"
  check "apply --no-prune は未管理を一覧表示する" contains "$OUT" "    x"
  check "apply --no-prune はバックアップを作らない" eq "$(backup_count "$tool")" 0

  run_dots "$tool" apply
  check "apply は成功する" eq "$RC" 0
  check "apply は未管理を削除して宣言と一致させる" eq "$(state_of "$tool")" "a b"
  check "apply は削除前に一覧をバックアップする" eq "$(backup_count "$tool")" 1
  check "バックアップに削除対象が入る" contains "$(cat "$HOME"/.dotfiles-backup/*/"$tool"-removed.txt)" "x"

  run_dots "$tool" apply
  check "差分がなければ何もしない" contains "$OUT" "(no unmanaged packages)"
  check "差分なしでバックアップを増やさない" eq "$(backup_count "$tool")" 1

  set_state "$tool" a b y
  reset_backups
  run_dots "$tool" prune --dry-run
  check "prune --dry-run は削除予定だけ表示する" contains "$OUT" "[dry-run] uninstall  y"
  check "prune --dry-run は状態を変えない" eq "$(state_of "$tool")" "a b y"
  run_dots "$tool" prune --backup-dir "$WORK/bk"
  check "prune は削除する" eq "$(state_of "$tool")" "a b"
  check "prune は --backup-dir に退避する" test -f "$WORK/bk/$tool-removed.txt"

  section "$tool: sync / merge"
  set_declared "$tool" a zz
  set_state "$tool" a c
  before="$(cat "$(declared_file "$tool")")"

  run_dots "$tool" sync --dry-run
  check "sync --dry-run は成功する" eq "$RC" 0
  check "sync --dry-run は追加・削除予定を表示する" contains "$OUT" "[remove] zz"
  check "sync --dry-run は宣言を変えない" eq "$(cat "$(declared_file "$tool")")" "$before"

  run_dots "$tool" sync
  check "削除を伴う sync は --yes なしで失敗する" eq "$RC" 2
  check "--yes が必要なことを示す" contains "$ERR" "--yes"
  check "失敗時は宣言を変えない" eq "$(cat "$(declared_file "$tool")")" "$before"

  run_dots "$tool" merge
  check "merge は --yes なしで成功する" eq "$RC" 0
  check "merge は追加だけ行い削除しない" contains "$(cat "$(declared_file "$tool")")" "zz"
  check "merge は実状態のパッケージを追加する" contains "$(cat "$(declared_file "$tool")")" "c"

  set_declared "$tool" a zz
  run_dots "$tool" sync --yes
  check "sync --yes は成功する" eq "$RC" 0
  check "sync --yes は宣言から削除する" not_contains "$(cat "$(declared_file "$tool")")" "zz"
  check "sync --yes は実状態を追加する" contains "$(cat "$(declared_file "$tool")")" "c"
  check "コメントを保持する" contains "$(cat "$(declared_file "$tool")")" "# ${tool}file"

  set_declared "$tool" a c
  set_state "$tool" a c
  run_dots "$tool" sync
  check "削除がなければ --yes なしで成功する" eq "$RC" 0

  section "$tool: diff / cache"
  run_dots "$tool" cache
  check "cache は成功しキャッシュを書く" test -e "$ROOT/$tool/${tool}file.cache"
  run_dots "$tool" cache extra
  check "cache は引数を取らない" eq "$RC" 1
  run_dots "$tool" diff
  check "diff は差分なしで成功する" contains "$OUT" "No diff"
  set_state "$tool" a c q
  DOTFILES_DIR="$ROOT" bash "$ROOT/$tool/update_${tool}cache.sh" >/dev/null
  run_dots "$tool" diff
  check "diff は差分があっても終了コード0" eq "$RC" 0
  check "diff は差分を表示する" contains "$OUT" "[+cache]"
  run_dots "$tool" diff --summary
  check "diff --summary は1行で示す" contains "$OUT" "cache のみ"
  run_dots "$tool" diff --exit-code
  check "diff --exit-code は差分があれば終了コード1" eq "$RC" 1
  check "diff --exit-code でも差分を表示する" contains "$OUT" "[+cache]"
  set_state "$tool" a c
  DOTFILES_DIR="$ROOT" bash "$ROOT/$tool/update_${tool}cache.sh" >/dev/null
  run_dots "$tool" diff --exit-code
  check "diff --exit-code は差分がなければ終了コード0" eq "$RC" 0
done

# ── brew ──────────────────────────────────────────────────────────────────────
section "brew: sync / merge / prune"
BREWFILE="$ROOT/macos/Brewfile"
reset_brew() {
  cat > "$BREWFILE" <<'BF'
# Brewfile
# ── 基本 ──────────────────────────────────────────────────────────────────────
brew "kept"
brew "gone"
BF
  rm -f "$ROOT/macos/Brewfile.local" "$STATE/brew_calls"
  printf 'brew "kept"\nbrew "fresh"\n' > "$STATE/brew_dump"
}
reset_brew
before="$(cat "$BREWFILE")"

run_dots brew sync --dry-run
check "brew sync --dry-run は成功する" eq "$RC" 0
check "brew sync --dry-run は削除予定を表示する" contains "$OUT" '[remove]    brew "gone"'
check "brew sync --dry-run は追加予定を表示する" contains "$OUT" '[add]       brew "fresh"'
check "brew sync --dry-run は Brewfile を変えない" eq "$(cat "$BREWFILE")" "$before"
check "brew sync --dry-run はキャッシュを書かない" test ! -e "$ROOT/macos/Brewfile.cache"

run_dots brew sync
check "削除を伴う brew sync は --yes なしで失敗する" eq "$RC" 2
check "brew sync の失敗メッセージが --yes を示す" contains "$ERR" "--yes"
check "失敗時は Brewfile を変えない" eq "$(cat "$BREWFILE")" "$before"

run_dots brew merge
check "brew merge は --yes なしで成功する" eq "$RC" 0
check "brew merge は削除しない" contains "$(cat "$BREWFILE")" 'brew "gone"'
check "brew merge は追加する" contains "$(cat "$BREWFILE")" 'brew "fresh"'

reset_brew
run_dots brew sync --yes
check "brew sync --yes は成功する" eq "$RC" 0
check "brew sync --yes は削除する" not_contains "$(cat "$BREWFILE")" 'brew "gone"'
check "brew sync --yes は追加する" contains "$(cat "$BREWFILE")" 'brew "fresh"'

run_dots brew prune --dry-run
check "brew prune --dry-run は成功する" eq "$RC" 0
check "brew prune --dry-run は --force なしで cleanup する" contains "$(cat "$STATE/brew_calls")" "cleanup bundle cleanup --file="
check "brew prune --dry-run は削除しない" not_contains "$(cat "$STATE/brew_calls")" "--force"
: > "$STATE/brew_calls"
run_dots brew prune
check "brew prune は成功する" eq "$RC" 0
check "brew prune は --force で cleanup する" contains "$(cat "$STATE/brew_calls")" "--force"
check "brew prune はインストールしない" not_contains "$(cat "$STATE/brew_calls")" "install"

: > "$STATE/brew_calls"
run_dots brew apply --no-prune --dry-run
check "brew apply --no-prune --dry-run は cleanup しない" not_contains "$(cat "$STATE/brew_calls")" "cleanup"

section "brew: 既存の行を書き換えない"
reset_brew
cat > "$BREWFILE" <<'BF'
# Brewfile

tap "org/tools"

# ── 基本 ──────────────────────────────────────────────────────────────────────
brew "server", restart_service: :changed
cask "org/tools/app"
mas "Filled"
BF
# 末尾に改行のない行
printf 'mas "Kept", id: 1' >> "$BREWFILE"
cat > "$STATE/brew_dump" <<'BF'
tap "org/tools"
brew "server"
brew "fresh"
cask "org/tools/app", trusted: true
mas "Filled", id: 2
mas "Kept", id: 9
mas "Local", id: 7
BF
cp "$BREWFILE" "$WORK/Brewfile.fixture"
LOCALFILE="$ROOT/macos/Brewfile.local"
reset_mas() {
  cp "$WORK/Brewfile.fixture" "$BREWFILE"
  printf '# local\nmas "Local", id: 3\n' > "$LOCALFILE"
}
check_kept_lines() {
  local result
  result="$(cat "$BREWFILE")"
  check "brew $1 は成功する" eq "$RC" 0
  check "brew $1 は見出し前の tap を残す" contains "$result" $'# Brewfile\n\ntap "org/tools"\n'
  check "brew $1 は手書きのオプションを残す" contains "$result" 'brew "server", restart_service: :changed'
  check "brew $1 は既存の行にオプションを足さない" not_contains "$result" "trusted"
  check "brew $1 は id のない mas を補完する" contains "$result" 'mas "Filled", id: 2'
}

reset_mas
run_dots brew merge
check_kept_lines merge
check "brew merge は mas の id の違いを表示する" contains "$OUT" '[differs]   mas "Kept": id 1 -> 9'
check "brew merge は記載の mas の id を残す" contains "$(cat "$BREWFILE")" $'mas "Kept", id: 1\n'
check "brew merge は Brewfile.local の違いを表示する" contains "$OUT" '[local differs] mas "Local": id 3 -> 7'
check "brew merge はインストール済みの mas の id を別の行に足す" contains "$(cat "$BREWFILE")" 'mas "Kept", id: 9'
check "brew merge は Brewfile.local の id を残し、インストール済みの id を足す" \
  eq "$(cat "$LOCALFILE")" $'# local\nmas "Local", id: 3\nmas "Local", id: 7'
check "brew merge は Brewfile.local のアプリを Brewfile に足さない" not_contains "$(cat "$BREWFILE")" 'mas "Local"'
merged="$(cat "$BREWFILE" "$LOCALFILE")"
run_dots brew merge
check "2回目の brew merge は何も変えない" eq "$(cat "$BREWFILE" "$LOCALFILE")" "$merged"
check "2回目の brew merge は id の違いを表示しない" not_contains "$OUT" "differs]"

reset_mas
run_dots brew sync --dry-run
check "brew sync --dry-run は mas の新旧 id を表示する" contains "$OUT" '[update]    mas "Kept": id 1 -> 9'
check "brew sync --dry-run は Brewfile.local の新旧 id を表示する" contains "$OUT" '[local update] mas "Local": id 3 -> 7'
run_dots brew sync
check "mas の id の置き換えは --yes が必要" eq "$RC" 2
check "--yes なしの失敗は新旧 id を表示する" contains "$OUT" 'mas "Local": id 3 -> 7'
check "--yes なしでは Brewfile を変えない" eq "$(cat "$BREWFILE")" "$(cat "$WORK/Brewfile.fixture")"
check "--yes なしでは Brewfile.local を変えない" eq "$(cat "$LOCALFILE")" $'# local\nmas "Local", id: 3'
run_dots brew sync --yes
check_kept_lines "sync --yes"
check "brew sync --yes は mas の id を置き換える" contains "$(cat "$BREWFILE")" $'mas "Kept", id: 9\n'
check "brew sync --yes は Brewfile.local の id も置き換える" eq "$(cat "$LOCALFILE")" $'# local\nmas "Local", id: 7'

# dump に同名で id の違うアプリが2つあり、記載の id がその一方なら変化ではない
printf 'mas "Kept", id: 1\n' >> "$STATE/brew_dump"
reset_mas
printf '# local\nmas "Local", id: 7\n' > "$LOCALFILE"
run_dots brew sync
check "同名アプリの id が dump にあれば --yes は不要" eq "$RC" 0
check "同名アプリの id が dump にあれば置き換えない" contains "$(cat "$BREWFILE")" $'mas "Kept", id: 1\n'
check "同名で id の違うアプリは追加する" contains "$(cat "$BREWFILE")" 'mas "Kept", id: 9'

rm -f "$ROOT/macos/Brewfile.local"
grep -v '^tap' "$STATE/brew_dump" > "$STATE/brew_dump.new"
mv "$STATE/brew_dump.new" "$STATE/brew_dump"
before="$(cat "$BREWFILE")"
run_dots brew sync
check "見出し前の tap の削除も --yes が必要" eq "$RC" 2
check "見出し前の tap の削除予定を表示する" contains "$OUT" '[remove]    tap "org/tools"'
check "tap の削除に失敗した場合は Brewfile を変えない" eq "$(cat "$BREWFILE")" "$before"
run_dots brew sync --yes
check "brew sync --yes は dump にない tap を削除する" not_contains "$(cat "$BREWFILE")" 'tap "org/tools"'

section "brew: mas は id で区別する"
cat > "$BREWFILE" <<'BF'
# ── 基本 ──────────────────────────────────────────────────────────────────────
mas "Same", id: 1
mas "Same", id: 2
BF
printf 'mas "Same", id: 3\n' > "$LOCALFILE"
printf 'mas "Same", id: %s\n' 1 2 3 > "$STATE/brew_dump"
for verb in merge sync; do
  run_dots brew "$verb"
  check "brew $verb は同名で id の違う2件を残す" \
    eq "$(grep -c '^mas "Same"' "$BREWFILE")" 2
  check "brew $verb は同名で id の違う Brewfile.local を残す" eq "$(cat "$LOCALFILE")" 'mas "Same", id: 3'
done
run_dots brew diff
check "brew diff は同名でも id がそろえば差分なし" contains "$OUT" "No diff"

printf 'mas "Same", id: %s\n' 1 8 9 > "$STATE/brew_dump"
rm -f "$LOCALFILE"
run_dots brew sync --yes
check "対応が決まらない id は置き換えず、削除と追加にする" \
  eq "$(grep '^mas' "$BREWFILE" | sort | tr '\n' ' ')" 'mas "Same", id: 1 mas "Same", id: 8 mas "Same", id: 9 '
printf 'mas "Same", id: 1\n' > "$STATE/brew_dump"
run_dots brew cache
run_dots brew diff
check "brew diff は同名で id の違う未導入を表示する" contains "$OUT" '[-files]  mas "Same", id: 8'

# dump は1回だけ: 2回目以降に内容が変わる brew でも、確認した内容がそのまま書かれる
cp "$STUBS/brew" "$WORK/brew.stub"
cat > "$STUBS/brew" <<'STUB'
#!/usr/bin/env bash
[[ "$1 ${2:-}" == "bundle dump" ]] || exit 0
for a in "$@"; do case "$a" in --file=*) f="${a#--file=}" ;; esac; done
echo x >> "$STATE/dump_count"
cp "$STATE/brew_dump" "$f"
printf 'mas "Once", id: 2\n' > "$STATE/brew_dump"
STUB
printf '# ── 基本 ──\nmas "Once", id: 1\n' > "$BREWFILE"
printf 'mas "Once", id: 1\n' > "$STATE/brew_dump"
: > "$STATE/dump_count"
run_dots brew sync
check "brew sync は dump を1回だけ実行する" eq "$(wc -l < "$STATE/dump_count" | tr -d ' ')" 1
check "brew sync は確認した dump の内容を書く" contains "$(cat "$BREWFILE")" 'mas "Once", id: 1'
cp "$WORK/brew.stub" "$STUBS/brew"

# 確認と書き込みの間の編集: キャッシュを書く cp に割り込んで宣言ファイルを変える
cat > "$STUBS/cp" <<'STUB'
#!/usr/bin/env bash
if [[ "${2:-}" == */Brewfile.cache && -n "${EDIT_FILE:-}" ]]; then
  printf 'brew "edited"\n' >> "$EDIT_FILE"
fi
exec /bin/cp "$@"
STUB
chmod +x "$STUBS/cp"
for target in "$BREWFILE" "$LOCALFILE"; do
  printf '# ── 基本 ──\nbrew "kept"\n' > "$BREWFILE"
  rm -f "$LOCALFILE"
  printf 'brew "kept"\nbrew "fresh"\n' > "$STATE/brew_dump"
  EDIT_FILE="$target" run_dots brew sync
  name="$(basename "$target")"
  check "実行中に $name が変わると brew sync は失敗する" eq "$RC" 1
  check "$name の変更で中止した理由を表示する" contains "$ERR" "中止しました"
  check "$name の変更で中止すると何も書き足さない" not_contains "$(cat "$BREWFILE")" 'brew "fresh"'
  check "$name への編集は残る" contains "$(cat "$target")" 'brew "edited"'
done
rm -f "$STUBS/cp" "$LOCALFILE"

# 照合の後の保存: Python がファイルを開く瞬間に割り込んで宣言ファイルを変える
#   SAVE_AT=write  照合の後、宣言ファイルの隣か宣言ファイルそのものを最初に書き込みで開く直前
#   SAVE_AT=swap   Brewfile を入れ替えた直後（入れ替えた一時ファイルを読む直前）
#   SAVE_AT=SIG*   Brewfile を入れ替えた直後にそのシグナルを送る
#   SAVE_AT=gone   Brewfile.local を入れ替えた直後。手元に来た内容を書き換え、Brewfile を消す
mkdir -p "$WORK/hook"
cat > "$WORK/hook/sitecustomize.py" <<'PY'
import os
import signal
import sys

pending = os.environ.get('SAVE_FILES', '').split(':')
at = os.environ.get('SAVE_AT')


def hook(event, args):
    if event != 'open' or not pending or not isinstance(args[0], str):
        return
    name = os.path.basename(args[0])
    writing = args[2] & (os.O_WRONLY | os.O_RDWR)
    if at.startswith('SIG'):
        if not writing and name.startswith('Brewfile.sync-'):
            pending.clear()
            os.kill(os.getpid(), getattr(signal, at))
        return
    if at == 'gone':
        if not writing and name.startswith('Brewfile.local.sync-'):
            drop = pending.pop()
            pending.clear()
            with open(args[0], 'a', encoding='utf-8') as f:
                f.write('brew "edited"\n')
            os.remove(drop)
        return
    if at == 'write':
        hit = writing and name.startswith('Brewfile')
    else:
        hit = not writing and name.startswith('Brewfile.sync-')
    if hit:
        files = pending[:]
        pending.clear()
        for path in files:
            with open(path, 'a', encoding='utf-8') as f:
                f.write('brew "edited"\n')


if at:
    sys.addaudithook(hook)
PY
reset_race() {
  printf '# ── 基本 ──\nbrew "kept"\n' > "$BREWFILE"
  printf 'brew "gone-local"\n' > "$LOCALFILE"
  printf 'brew "kept"\nbrew "fresh"\n' > "$STATE/brew_dump"
}
for target in "$BREWFILE" "$LOCALFILE"; do
  name="$(basename "$target")"
  reset_race
  PYTHONPATH="$WORK/hook" SAVE_AT=write SAVE_FILES="$target" run_dots brew sync --yes
  check "照合の後に $name が保存されると brew sync は失敗する" eq "$RC" 1
  check "照合の後の $name への保存は残る" contains "$(cat "$target")" 'brew "edited"'
  check "照合の後に $name が保存されると Brewfile を更新しない" not_contains "$(cat "$BREWFILE")" 'brew "fresh"'
  check "照合の後に $name が保存されると Brewfile.local を更新しない" contains "$(cat "$LOCALFILE")" 'brew "gone-local"'
done
reset_race
rm "$LOCALFILE"
PYTHONPATH="$WORK/hook" SAVE_AT=write SAVE_FILES="$LOCALFILE" run_dots brew sync --yes
check "書き換えない Brewfile.local が照合の後に作られても brew sync は失敗する" eq "$RC" 1
check "そのとき Brewfile は更新しない" not_contains "$(cat "$BREWFILE")" 'brew "fresh"'
reset_race
PYTHONPATH="$WORK/hook" SAVE_AT=swap SAVE_FILES="$BREWFILE:$LOCALFILE" run_dots brew sync --yes
check "入れ替えの途中で両方が保存されると brew sync は失敗する" eq "$RC" 1
check "入れ替えた後の Brewfile への保存も残る" contains "$(cat "$BREWFILE")" 'brew "edited"'
check "入れ替える前の Brewfile.local への保存も残る" contains "$(cat "$LOCALFILE")" 'brew "edited"'
check "戻せないファイルがあれば、何も書いていないとは表示しない" not_contains "$OUT" '何も書かずに'
check "戻せなかった Brewfile の元の内容を残す" \
  eq "$(cat "$BREWFILE".sync-*)" $'# ── 基本 ──\nbrew "kept"'
rm -f "$BREWFILE".sync-*
reset_race
PYTHONPATH="$WORK/hook" SAVE_AT=gone SAVE_FILES="$BREWFILE" run_dots brew sync --yes
check "Brewfile を戻せなくても brew sync は失敗する" eq "$RC" 1
check "Brewfile を戻せなくても Brewfile.local は戻す" \
  eq "$(cat "$LOCALFILE")" $'brew "gone-local"\nbrew "edited"'
check "消された Brewfile の元の内容を残す" \
  eq "$(cat "$BREWFILE".sync-*)" $'# ── 基本 ──\nbrew "kept"'
rm -f "$BREWFILE".sync-*
for sig in SIGINT SIGTERM SIGHUP; do
  reset_race
  PYTHONPATH="$WORK/hook" SAVE_AT="$sig" SAVE_FILES="$BREWFILE" run_dots brew sync --yes
  check "書き戻し中の $sig では中断せず、両方を書き終える" \
    eq "$RC:$(grep -c fresh "$BREWFILE"):$(cat "$LOCALFILE")" "0:1:"
done
reset_race
chmod 640 "$BREWFILE"
mv "$LOCALFILE" "$WORK/linked.local"
ln -s "$WORK/linked.local" "$LOCALFILE"
run_dots brew sync --yes
check "保存がなければ両方を更新する" eq "$RC:$(cat "$BREWFILE"):$(cat "$LOCALFILE")" \
  $'0:# ── 基本 ──\nbrew "kept"\n\n# ── 未分類 ────────────────────────────────────────────────────────────────────\nbrew "fresh":'
check "Brewfile の権限を変えない" test -n "$(find "$BREWFILE" -perm 640)"
check "Brewfile.local がシンボリックリンクなら、リンクのまま実体を更新する" test -L "$LOCALFILE"
check "一時ファイルを残さない" eq "$(find "$ROOT/macos" "$WORK/linked.local"* -name '*.sync-*' | wc -l | tr -d ' ')" 0
rm -f "$LOCALFILE" "$WORK/linked.local"
chmod 644 "$BREWFILE"

mkdir "$ROOT/macos/.brewfile-sync.lock"
printf '# ── 基本 ──\nbrew "kept"\n' > "$BREWFILE"
printf 'brew "kept"\nbrew "fresh"\n' > "$STATE/brew_dump"
run_dots brew sync
check "ロックがあれば実行しない" eq "$RC" 1
check "ロックがあれば Brewfile を変えない" not_contains "$(cat "$BREWFILE")" 'brew "fresh"'
check "他の実行のロックは消さない" test -d "$ROOT/macos/.brewfile-sync.lock"
rmdir "$ROOT/macos/.brewfile-sync.lock"
run_dots brew sync
check "brew sync は終了時にロックを残さない" test ! -e "$ROOT/macos/.brewfile-sync.lock"

# 名前やコメントの中の「id: 数字」は ID として読まない
cat > "$BREWFILE" <<'BF'
# ── 基本 ──
mas "Build id: 123", id: 456
mas "Cmt", id: 7 # id: 999
BF
printf 'mas "Build id: 123", id: 456\nmas "Cmt", id: 7\n' > "$STATE/brew_dump"
before="$(cat "$BREWFILE")"
run_dots brew sync
check "名前やコメントの id: があっても brew sync は変えない" eq "$RC:$(cat "$BREWFILE")" "0:$before"
run_dots brew diff
check "名前やコメントの id: があっても brew diff は差分なし" contains "$OUT" "No diff"
run_dots brew apply --no-prune --dry-run
check "名前やコメントの id: があっても brew apply は追加しない" contains "$OUT" "No missing Brewfile entries"

# ── copilot ───────────────────────────────────────────────────────────────────
section "copilot: type を省略した MCP 一覧"
mkdir -p "$ROOT/ai/copilot/mcp"
cp "$REPO"/ai/copilot/mcp/*.sh "$ROOT/ai/copilot/mcp/"
printf '[{"name":"srv","type":"local","command":"srv","args":["serve"],"tools":["*"]}]\n' \
  > "$ROOT/ai/copilot/mcp/servers.json"
cat > "$STUBS/copilot" <<'STUB'
#!/usr/bin/env bash
if [[ "$1 $2" == "mcp list" ]]; then
  cat "$STATE/copilot_list"
else
  echo "$*" >> "$STATE/copilot_calls"
fi
STUB
chmod +x "$STUBS/copilot"
set_copilot() { printf '{"mcpServers":{"srv":{"source":"user","args":["serve"],"tools":["*"]%s}}}\n' "$1" > "$STATE/copilot_list"; }

: > "$STATE/copilot_calls"
set_copilot ',"command":"srv"'
run_dots copilot diff --exit-code
check "type がなく command があれば一致する" eq "$RC" 0
run_dots copilot apply --mcp-only --no-prune
check "一致する MCP は再登録しない" eq "$RC:$(cat "$STATE/copilot_calls")" "0:"
set_copilot ',"command":"srv","type":"http"'
run_dots copilot diff --exit-code
check "異なる type は不一致" contains "$OUT" "[~config]  srv"
set_copilot ''
run_dots copilot diff --exit-code
check "type も command もなければ不一致" contains "$OUT" "[~config]  srv"

# ── dock ──────────────────────────────────────────────────────────────────────
section "dock: sync / merge"
DOCKFILE="$PRIVATE/macos/dockfile"
reset_dock() {
  printf 'dock\t/Applications/Foo.app\ndock\t/nonexistent/Other.app\n' > "$DOCKFILE"
  printf '/Applications/Foo.app\n/Applications/Bar.app\n' > "$STATE/dock"
  printf 'Home -> file:///sidebar-fixture/home/\n' > "$STATE/sidebar"
}
reset_dock
before="$(cat "$DOCKFILE")"

run_dots dock sync --dry-run
check "dock sync --dry-run は成功する" eq "$RC" 0
check "dock sync --dry-run は他マシン由来の項目の削除予定を表示する" contains "$OUT" "[remove] dock"$'\t'"/nonexistent/Other.app"
check "dock sync --dry-run は追加予定を表示する" contains "$OUT" "[add]    dock"$'\t'"/Applications/Bar.app"
check "dock sync --dry-run は dockfile を変えない" eq "$(cat "$DOCKFILE")" "$before"

run_dots dock sync
check "削除を伴う dock sync は --yes なしで失敗する" eq "$RC" 2
check "dock merge の案内を出す" contains "$ERR" "dots dock merge"
check "失敗時は dockfile を変えない" eq "$(cat "$DOCKFILE")" "$before"

run_dots dock merge
check "dock merge は --yes なしで成功する" eq "$RC" 0
check "dock merge は他マシン由来の項目を保持する" contains "$(cat "$DOCKFILE")" "/nonexistent/Other.app"
check "dock merge は実機の項目を追加する" contains "$(cat "$DOCKFILE")" "/Applications/Bar.app"

reset_dock
run_dots dock sync --yes
check "dock sync --yes は成功する" eq "$RC" 0
check "dock sync --yes は他マシン由来の項目を削除する" not_contains "$(cat "$DOCKFILE")" "/nonexistent/Other.app"
check "dock sync --yes は実機の項目を追加する" contains "$(cat "$DOCKFILE")" "/Applications/Bar.app"
run_dots dock sync
check "削除がなければ dock sync は --yes なしで成功する" eq "$RC" 0

# ホーム配下は "~" で書き出し、"~" でも絶対パスでも同じ項目として扱う
mkdir -p "$HOME/Stack"
printf '%s\n' "$HOME/Stack" > "$STATE/dock"
printf 'Stack -> file://%s/Stack/\n' "$HOME" > "$STATE/sidebar"
printf 'dock\t%s/Stack\nsidebar\tStack\tfile://%s/Stack/\n' "$HOME" "$HOME" > "$DOCKFILE"
tilde=$'dock\t~/Stack\nsidebar\tStack\tfile://~/Stack/'
run_dots dock sync --dry-run
check "dock sync --dry-run は ~ への書き換え予定を表示する" contains "$OUT" "[rewrite] dock"$'\t'"~/Stack"
run_dots dock sync
check "dock sync は絶対パスを削除扱いせず --yes なしで成功する" eq "$RC" 0
check "dock sync はホーム配下を ~ で書き出す" eq "$(cat "$DOCKFILE")" "$tilde"
run_dots dock sync --dry-run
check "表記が変わらなければ書き換え予定を出さない" not_contains "$OUT" "[rewrite]"
run_dots dock merge
check "dock merge は ~ の項目を重複させない" eq "$(cat "$DOCKFILE")" "$tilde"
run_dots dock diff --exit-code
check "dock diff は ~ の項目を実機と一致と判定する" eq "$RC" 0

# ── shortcuts（適用計画は純粋関数なので直接検証する） ─────────────────────────
section "shortcuts: 適用計画（plan_apply / plan_sync）"
if python3 - "$REPO/macos" <<'PYTEST'
import sys

sys.path.insert(0, sys.argv[1])
import keyboard_shortcuts as ks

managed = {"A": {"x": "1", "y": "2"}}
current = {"A": {"y": "9", "z": "3"}, "B": {"q": "4"}}


def by_domain(plans):
    return {plan["domain"]: plan for plan in plans}


full = by_domain(ks.plan_apply(managed, current, "apply"))
assert full["A"]["final"] == {"x": "1", "y": "2"}, full
assert (full["A"]["added"], full["A"]["updated"], full["A"]["removed"]) == (["x"], ["y"], ["z"])
assert full["B"]["final"] is None and full["B"]["removed"] == ["q"], full

keep = by_domain(ks.plan_apply(managed, current, "apply-keep"))
assert keep["A"]["final"] == {"x": "1", "y": "2", "z": "3"}, keep
assert keep["A"]["removed"] == [] and "B" not in keep, keep

prune = by_domain(ks.plan_apply(managed, current, "prune"))
assert prune["A"]["final"] == {"y": "9"} and prune["A"]["removed"] == ["z"], prune
assert prune["A"]["added"] == [] and prune["A"]["updated"] == [], prune
assert prune["B"]["final"] is None and prune["B"]["removed"] == ["q"], prune

assert ks.plan_apply({"A": {"x": "1"}}, {"A": {"x": "1"}}, "apply") == []

result, changes = ks.plan_sync(managed, current, add_only=False)
assert result == {"A": {"y": "9", "z": "3"}, "B": {"q": "4"}}, result
assert "[remove] A: x" in changes and "[add]    A: z = 3" in changes, changes

result, changes = ks.plan_sync(managed, current, add_only=True)
assert result["A"] == {"x": "1", "y": "9", "z": "3"}, result
assert not [c for c in changes if c.startswith("[remove]")], changes
PYTEST
then
  echo "  ok   - plan_apply（apply / apply-keep / prune）と plan_sync（sync / merge）"
else
  echo "  FAIL - plan_apply / plan_sync" >&2
  FAILURES=$((FAILURES + 1))
fi
run_dots shortcuts prune --yes
check "shortcuts prune は --yes を受け付けない" eq "$RC" 1

# ── dots check: gh のログイン状態（_check_gh_auth_summary） ────────────────────
section "dots check の gh 認証検査"
GH_STUBS="$WORK/gh-stubs"
mkdir -p "$GH_STUBS" "$HOME/.config/gh"
cat > "$GH_STUBS/gh" <<'STUB'
#!/usr/bin/env bash
cat "$STATE/gh-out"
exit "$(cat "$STATE/gh-rc")"
STUB
cat > "$GH_STUBS/uname" <<'STUB'
#!/usr/bin/env bash
cat "$STATE/uname"
STUB
chmod +x "$GH_STUBS/gh" "$GH_STUBS/uname"
unset SSH_CONNECTION  # SSH 越しに実行しても各ケースの結果が変わらないようにする
GH_FUNC="$(sed -n '/^_check_gh_auth_summary() {/,/^}/p' "$REPO/bin/unix/dots")"

# run_gh_check RC OUTPUT [UNAME]: スタブの gh（終了コード・出力）と uname を設定して関数を実行する
run_gh_check() {
  printf '%s\n' "$2" > "$STATE/gh-out"
  printf '%s\n' "$1" > "$STATE/gh-rc"
  printf '%s\n' "${3:-Darwin}" > "$STATE/uname"
  RC=0
  OUT="$(PATH="$GH_STUBS:$PATH" bash -c 'eval "$1"; _check_gh_auth_summary; rc=$?; printf "%s\n" "state=${GH_AUTH_STATE}" >&2; exit "$rc"' _ "$GH_FUNC" 2>"$STATE/gh-state")" || RC=$?
  GH_STATE="$(cat "$STATE/gh-state")"
}
rm -f "$HOME/.config/gh/hosts.yml"

run_gh_check 0 "  - Token scopes: 'gist', 'read:org', 'repo', 'workflow'"
check "有効で workflow スコープあり: 警告なし" eq "$RC$OUT" "0"
check "有効なら state=ok" eq "$GH_STATE" "state=ok"

run_gh_check 0 "  - Token scopes: 'gist', 'read:org', 'repo'"
check "workflow スコープなし: 警告" contains "$OUT" "workflow スコープがありません"
check "workflow スコープなし: 終了コード1" eq "$RC" 1

run_gh_check 0 "  - Active account: true"
check "scopes 行が無い（fine-grained 等）: 警告なし" eq "$RC$OUT" "0"

run_gh_check 1 "  - The token in default is invalid."
check "トークン失効: 警告" contains "$OUT" "トークンが無効です"

run_gh_check 1 "You are not logged into any GitHub hosts."
check "未ログイン: 警告" contains "$OUT" "ログインしていません"

run_gh_check 1 "error connecting to api.github.com"
check "ネットワーク不通など原因不明: 警告なし" eq "$RC$OUT" "0"
check "原因不明は ok ではなく skipped" contains "$GH_STATE" "state=skipped"

printf 'github.com:\n    oauth_token: gho_dummy\n' > "$HOME/.config/gh/hosts.yml"
run_gh_check 0 "  - Token scopes: 'repo', 'workflow'"
check "macOS で hosts.yml に平文保存: 警告" contains "$OUT" "平文保存"
run_gh_check 0 "  - Token scopes: 'repo', 'workflow'" Linux
check "Linux では平文保存を警告しない" eq "$RC$OUT" "0"

SSH_CONNECTION="1 2 3 4" run_gh_check 1 "  - The token in default is invalid."
check "macOS の SSH セッションでは検査しない" eq "$RC$OUT" "0"
check "SSH セッションは skipped" contains "$GH_STATE" "state=skipped"
rm -f "$HOME/.config/gh/hosts.yml"

echo
if (( FAILURES > 0 )); then
  echo "FAILED: ${FAILURES} 件" >&2
  exit 1
fi
echo "All tests passed."
