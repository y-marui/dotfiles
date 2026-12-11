#!/usr/bin/env bash
# scripts/doc-lint.py と git/hooks の doc-lint 連携の回帰テスト。
# 一時ディレクトリのリポジトリとログだけを使い、実リポジトリや ~/.local/state には触れない。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$ROOT/scripts/doc-lint.py"
WORK="$(mktemp -d)"
FAILURES=0
trap 'rm -rf "$WORK"' EXIT
export DOC_LINT_LOG="$WORK/state/deviations.log"
# ブロック開始日は既定で未設定（実際の ~/.config/doc-lint は読まない）。各テストが環境変数で与える
export DOC_LINT_CONFIG="$WORK/no-settings.toml"
unset DOC_LINT_BLOCK_START DOC_LINT_NOW
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

check() { # name, expected, actual
  if [[ "$2" == "$3" ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected '$2', got '$3'"
    FAILURES=$((FAILURES + 1))
  fi
}

REPO="$WORK/myrepo"
mkdir -p "$REPO/docs/dev-charter" "$REPO/private" "$REPO/sub"
git -C "$REPO" init -q
cd "$REPO"
python3 -c "print('line\n' * 250, end='')" > big.md
printf -- '---\ndescription: ok\n---\nbody\n' > good.md
printf 'plain\n' > docs/nofm.md
printf -- '---\ndescription: |\n  multi\n---\nx\n' > docs/multi.md
printf 'x\n' > README.md
printf 'x\n' > AGENTS.md
printf 'x\n' > sub/CLAUDE.md
printf 'x\n' > sub/out-of-scope.md
python3 -c "print('line\n' * 250, end='')" > docs/dev-charter/vendored.md
python3 -c "print('line\n' * 250, end='')" > private/secret-title.md
git add -A

err="$(python3 "$TOOL" 2>&1 >/dev/null)"; rc=$?
check "exit code 0 with warnings" 0 "$rc"
check "header" 1 "$(grep -c 'doc-lint (warn only): 5 file' <<<"$err")"
check "default scope reaches sub/" 1 "$(grep -c 'sub/out-of-scope.md' <<<"$err")"
check "lines warning" 1 "$(grep -c 'big.md: lines 250>200' <<<"$err")"
check "frontmatter warnings" 5 "$(grep -cE 'frontmatter (no-frontmatter|multiline-description)' <<<"$err")"
check "good/README/AGENTS.md/CLAUDE.md/vendored not reported" 0 "$(grep -cE 'good.md|README|AGENTS|CLAUDE|vendored' <<<"$err")"
check "log rows" 7 "$(wc -l < "$DOC_LINT_LOG" | tr -d ' ')"
check "log has 6 TSV columns" 6 "$(head -1 "$DOC_LINT_LOG" | awk -F'\t' '{print NF}')"
check "log repo name" myrepo "$(head -1 "$DOC_LINT_LOG" | cut -f2)"

# 未ステージのファイルは対象外
: >| "$DOC_LINT_LOG"
printf 'unstaged\n' > docs/unstaged.md
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "unstaged ignored" 0 "$(grep -c unstaged <<<"$err")"

# .doc-lint.toml: scope=all + [[exclude]]。private/ のパスは表示・記録しない
cat > .doc-lint.toml <<'TOML'
scope = "all"
[[exclude]]
path = "docs/dev-charter/**"
reason = "subtreeで取り込んだ他人の文書"
[[exclude]]
path = "docs/multi.md"
reason = "原文照合のため原文のまま置く"
[[exclude]]
path = "nothing/**"
reason = "何にも一致しない"
TOML
git add -A
: >| "$DOC_LINT_LOG"
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "big.md is not exempt" 1 "$(grep -c 'big.md: lines' <<<"$err")"
check "docs/nofm.md is not exempt" 1 "$(grep -c 'docs/nofm.md' <<<"$err")"
check "scope all reaches sub/" 1 "$(grep -c 'sub/out-of-scope.md' <<<"$err")"
check "exclude honored" 0 "$(grep -cE 'multi|vendored' <<<"$err")"
check "private path redacted" 0 "$(grep -c secret-title <<<"$err$(cat "$DOC_LINT_LOG")")"
check "private redaction shown" 1 "$(grep -c 'private/<redacted>' <<<"$err")"
# 手動 doc-lint: 除外の一覧・理由・件数、何にも一致しない除外
set +e
out="$(python3 "$TOOL" --all 2>&1)"; rc=$?
set -e
check "--all valid config exits 0" 0 "$rc"
check "--all exclude count" 1 "$(grep -c 'doc-lint: exclude: 3 entry(ies), 2 file(s) excluded from every check' <<<"$out")"
check "--all lists exclude with reason and count" 1 "$(grep -c 'doc-lint:   docs/multi.md (1 file(s)): 原文照合のため原文のまま置く' <<<"$out")"
check "--all reports unused exclude" 1 "$(grep -c 'exclude entry matches no Markdown file in scope: nothing/\*\*' <<<"$out")"
check "--all does not list excluded file names" 0 "$(grep -cE '^  (docs/multi|docs/dev-charter)' <<<"$out")"

# [[exclude]] は理由が必須: 空なら無効（検査され、エラーを報告し、手動 doc-lint は 1 で終了）
cp .doc-lint.toml "$WORK/valid.toml"
cat >> .doc-lint.toml <<'TOML'
[[exclude]]
path = "docs/nofm.md"
reason = "  "
[[exclude]]
reason = "no path"
TOML
git add -A
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "exclude without a reason is reported" 1 "$(grep -c "exclude docs/nofm.md: 'reason' is required" <<<"$err")"
check "exclude without a path is reported" 1 "$(grep -c "exclude #5: 'path' is required" <<<"$err")"
check "exclude without a reason does not exclude" 1 "$(grep -c 'docs/nofm.md: frontmatter' <<<"$err")"
set +e
python3 "$TOOL" --all >/dev/null 2>&1; rc=$?
set -e
check "--all exits 1 on a config error" 1 "$rc"
cp "$WORK/valid.toml" .doc-lint.toml

# 廃止したキー（exempt_*）はエラーで、効かない（無音の除外にならない）
cat > .doc-lint.toml <<'TOML'
exempt_all = ["docs/multi.md"]
exempt_size = ["big.md"]
exempt_frontmatter = ["docs/nofm.md"]
TOML
git add -A
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "removed exempt_size is an error" 1 "$(grep -c "'exempt_size' is removed: move each file to a \[\[grace\]\]" <<<"$err")"
check "removed exempt_frontmatter is an error" 1 "$(grep -c "'exempt_frontmatter' is removed:.*\[\[exclude\]\]" <<<"$err")"
check "removed exempt_all is an error" 1 "$(grep -c "'exempt_all' is removed: use \[\[exclude\]\]" <<<"$err")"
check "removed exempt_size is not honored" 1 "$(grep -c 'big.md: lines' <<<"$err")"
check "removed exempt_frontmatter is not honored" 1 "$(grep -c 'docs/nofm.md: frontmatter' <<<"$err")"
check "removed exempt_all is not honored" 1 "$(grep -c 'docs/multi.md: frontmatter' <<<"$err")"
set +e
python3 "$TOOL" --all >/dev/null 2>&1; rc=$?
set -e
check "--all exits 1 with removed keys" 1 "$rc"
# 不正な scope と未知のキーも報告する（scope は広げるだけで、検査対象を狭めない）
printf 'scope = "narrow"\nexempt = ["big.md"]\n' > .doc-lint.toml
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "invalid scope reported" 1 "$(grep -c "scope: must be one of default, all (got 'narrow')" <<<"$err")"
check "unknown key reported" 1 "$(grep -c "unknown key 'exempt'" <<<"$err")"
check "default scope still checks everything it covers" 1 "$(grep -c 'big.md: lines' <<<"$err")"
printf 'this is = not toml\n' > .doc-lint.toml
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "unparsable config is reported" 1 "$(grep -c 'cannot read the file' <<<"$err")"
cp "$WORK/valid.toml" .doc-lint.toml
git add -A

# 変更履歴（CHANGELOG*.md と *-changelog.md）は長さを制限しない
{ printf -- '---\ndescription: "log"\n---\n'; for i in $(seq 250); do echo "- entry $i"; done; } > app-changelog.md
{ printf -- '---\ndescription: "log"\n---\n'; for i in $(seq 250); do echo "- entry $i"; done; } > CHANGELOG.md
git add -A
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "changelog files exempt from size" 0 "$(grep -cE 'changelog.md|CHANGELOG.md' <<<"$err")"

# 10件を超える警告は省略表示
for i in $(seq 1 12); do printf 'x\n' > "w$i.md"; done
git add -A
err="$(python3 "$TOOL" 2>&1 >/dev/null)"
check "output truncated at 10" 1 "$(grep -c '\.\.\. and .* more' <<<"$err")"

# Doc-Lint-Override: 理由付きで追記
printf 'feat: x\n\nDoc-Lint-Override: 長い一次資料のため\n' > "$WORK/msg"
: >| "$DOC_LINT_LOG"
python3 "$TOOL" --commit-msg "$WORK/msg" 2>&1
check "override rows have reason column" "長い一次資料のため" "$(head -1 "$DOC_LINT_LOG" | cut -f7)"
printf 'feat: x\n' > "$WORK/msg2"
: >| "$DOC_LINT_LOG"
python3 "$TOOL" --commit-msg "$WORK/msg2"
check "no override, no rows" 0 "$(wc -l < "$DOC_LINT_LOG" | tr -d ' ')"

# --all: 作業ツリー全体（未ステージ・未追跡を含む）を stdout に全件表示し、ログは書かない
: >| "$DOC_LINT_LOG"
printf 'untracked\n' > docs/untracked.md
out="$(python3 "$TOOL" --all 2>/dev/null)"
check "--all reports untracked file" 1 "$(grep -c 'docs/untracked.md' <<<"$out")"
check "--all not truncated" 0 "$(grep -c '\.\.\. and .* more' <<<"$out")"
check "--all shows all 12 w*.md" 12 "$(grep -cE '^  w[0-9]+\.md' <<<"$out")"
check "--all writes no log" 0 "$(wc -l < "$DOC_LINT_LOG" | tr -d ' ')"
check "--all has no override hint" 0 "$(grep -c 'Doc-Lint-Override' <<<"$out")"
rm docs/untracked.md

# --- ブロック日程表（block_line の定数） ---
sched="$(python3 - "$TOOL" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("dl", sys.argv[1])
m = importlib.util.module_from_spec(spec); sys.modules['dl'] = m; spec.loader.exec_module(m)
print(" ".join(f"{m.block_line(t):.4f}" for t in (0, 28, 89, 90, 200)))
PY
)"
check "block line schedule t=0,28,89,90,200" "3.0000 1.7358 1.0833 1.0000 1.0000" "$sched"

# --- ブロック（commit-msg ステージ）: 一時リポジトリ・時刻差し替え ---
BREPO="$WORK/blockrepo"
mkdir -p "$BREPO"
git -C "$BREPO" init -q
cd "$BREPO"
mkbody() { # name, body line count
  { printf -- '---\ndescription: ok\n---\n'; python3 -c "print('line\n' * $2, end='')"; } > "$1"
}
printf 'seed\n' > seed.txt; git add seed.txt; git commit -q -m seed
mkbody a.md 700   # r=3.5
mkbody b.md 450   # r=2.25
mkbody c.md 210   # r=1.05
mkbody d.md 170   # r=0.85
printf 'no frontmatter\n' > nodesc.md
git add -A
printf 'feat: x\n' > "$WORK/nomsg"
printf 'feat: x\n\nDoc-Lint-Override: 一次資料のため\n' > "$WORK/yesmsg"

commit_msg() { # message file -> sets rc, err (stderr)
  set +e
  err="$(python3 "$TOOL" --commit-msg "$1" 2>&1 >/dev/null)"; rc=$?
  set -e
}
pre_commit() { err="$(python3 "$TOOL" 2>&1 >/dev/null)"; }

# 開始日が未設定なら何もブロックしない（警告のみ）
: >| "$DOC_LINT_LOG"
commit_msg "$WORK/nomsg"
check "unset start: not blocked" 0 "$rc"
pre_commit
check "unset start: warn only header" 1 "$(grep -c 'doc-lint (warn only)' <<<"$err")"
check "unset start: no near-block warning" 0 "$(grep -c 'near block' <<<"$err")"

# 開始日が未来ならまだブロックしない
export DOC_LINT_BLOCK_START=2027-03-01 DOC_LINT_NOW=2027-02-28
commit_msg "$WORK/nomsg"
check "before start date: not blocked" 0 "$rc"
pre_commit
check "before start date: says when blocking starts" 1 "$(grep -c 'warn only' <<<"$err")"

# t=0: ライン 3.0 倍。a(3.5)と frontmatter 欠落だけがブロック。b(2.25)はライン近く
export DOC_LINT_NOW=2027-03-01
commit_msg "$WORK/nomsg"
check "t=0: blocked exit code" 10 "$rc"
check "t=0: a.md blocked" 1 "$(grep -c 'a.md: .*size 3.50x > block line 3.00x \[BLOCK\]' <<<"$err")"
check "t=0: nodesc.md blocked (frontmatter)" 1 "$(grep -c 'nodesc.md: .*frontmatter no-frontmatter \[BLOCK\]' <<<"$err")"
check "t=0: b.md not blocked" 0 "$(grep -c 'b.md: .*BLOCK' <<<"$err")"
check "t=0: only blocking files listed in block message" 0 "$(grep -cE '(^| )(b|c|d)\.md:' <<<"$err")"
check "t=0: bypass hint" 1 "$(grep -c "Doc-Lint-Override: <reason>" <<<"$err")"
pre_commit
check "t=0: pre-commit reports without blocking" 1 "$(grep -c 'a.md: .*\[BLOCK\]' <<<"$err")"
check "t=0: b.md near block" 1 "$(grep -c 'b.md: .*2.25x is at least 75% of the block line 3.00x (near block)' <<<"$err")"
check "t=0: blocking header" 1 "$(grep -c 'doc-lint: 4 file(s), 2 blocking (blocking on since 2027-03-01 (day 0, size block line 3.00x))' <<<"$err")"

# t=28: ライン 1.74 倍。a と b がブロック。c(1.05)はライン未満で、目標超過の警告だけ
export DOC_LINT_NOW=2027-03-29
commit_msg "$WORK/nomsg"
check "t=28: blocked" 10 "$rc"
check "t=28: b.md blocked" 1 "$(grep -c 'b.md: .*size 2.25x > block line 1.74x \[BLOCK\]' <<<"$err")"
pre_commit
check "t=28: c.md target exceeded but not blocked" 1 "$(grep -c 'c.md: lines 210>200$' <<<"$err")"

# t=90 以降: ライン 1.0 倍。c がブロックされ、d(0.85)は「あと少しでブロック」
export DOC_LINT_NOW=2027-06-01
commit_msg "$WORK/nomsg"
check "t>=90: blocked" 10 "$rc"
check "t>=90: c.md blocked" 1 "$(grep -c 'c.md: .*size 1.05x > block line 1.00x \[BLOCK\]' <<<"$err")"
pre_commit
check "t>=90: d.md near block" 1 "$(grep -c 'd.md: .*near block' <<<"$err")"
check "t>=90: d.md not blocked" 0 "$(grep -c 'd.md: .*\[BLOCK\]' <<<"$err")"

# Doc-Lint-Override: ブロックを回避し、理由を 7 列目に残す
: >| "$DOC_LINT_LOG"
commit_msg "$WORK/yesmsg"
check "override: not blocked" 0 "$rc"
check "override: reason in column 7" "一次資料のため" "$(grep -m1 'a.md' "$DOC_LINT_LOG" | cut -f7)"
printf 'feat: x\n\nDoc-Lint-Override:   \n' > "$WORK/emptymsg"
commit_msg "$WORK/emptymsg"
check "override with empty reason does not bypass" 10 "$rc"

# merge commit 中はブロックしない
git rev-parse HEAD > .git/MERGE_HEAD
commit_msg "$WORK/nomsg"
check "merge in progress: not blocked" 0 "$rc"
rm .git/MERGE_HEAD

# 開始日の指定: 設定ファイル（環境変数が優先）。不正な値は無効（ブロックしない）
unset DOC_LINT_BLOCK_START
printf 'block_start = 2027-03-01\n' > "$DOC_LINT_CONFIG"
commit_msg "$WORK/nomsg"
check "settings file start date (TOML date) blocks" 10 "$rc"
printf 'block_start = "2027-03-01"\n' > "$DOC_LINT_CONFIG"
commit_msg "$WORK/nomsg"
check "settings file start date (string) blocks" 10 "$rc"
printf 'block_start = "someday"\n' > "$DOC_LINT_CONFIG"
commit_msg "$WORK/nomsg"
pre_commit
check "invalid start date: not blocked" 0 "$rc"
check "invalid start date: reported" 1 "$(grep -c 'invalid block_start' <<<"$err")"
rm -f "$DOC_LINT_CONFIG"
export DOC_LINT_BLOCK_START=2027-03-01

# 判定はステージされたファイルのみ（HEAD との比較なし）: ステージを外せばブロックされない
git reset -q
git add seed.txt
commit_msg "$WORK/nomsg"
check "nothing staged: not blocked" 0 "$rc"
git add -A

# 猶予: 上限内ならブロックされず毎回警告。上限超過は日程表に関わらずブロック。理由は必須
cat > .doc-lint.toml <<'TOML'
[[grace]]
path = "a.md"
max_lines = 800
reason = "長い一次資料の転記"
[[grace]]
path = "b.md"
max_lines = 400
reason = "上限の例"
[[grace]]
path = "c.md"
max_lines = 300
[[grace]]
path = "unused-*.md"
max_lines = 300
reason = "対象なし"
TOML
git add -A
export DOC_LINT_NOW=2027-03-01
commit_msg "$WORK/nomsg"
check "grace: blocked only by remaining files" 10 "$rc"
check "grace: a.md within its cap is not blocked" 0 "$(grep -c 'a.md' <<<"$err")"
check "grace: b.md over its cap is blocked (cap is absolute)" 1 "$(grep -c 'b.md: .*size 1.12x > grace cap 1.00x \[BLOCK\]' <<<"$err")"
pre_commit
check "grace: warns within the cap" 1 "$(grep -c 'a.md: grace: lines 700/800, tokens [0-9]*/6000 (reason: 長い一次資料の転記)' <<<"$err")"
check "grace: entry without a reason is ignored and reported" 1 "$(grep -c "grace c.md: 'reason' is required" <<<"$err")"
check "grace: the ignored entry leaves c.md under the schedule" 0 "$(grep -c 'c.md: .*grace:' <<<"$err")"
check "grace: no bypass-free log row for a within a cap" 0 "$(grep -c 'a.md' <<<"$(python3 "$TOOL" 2>&1 >/dev/null | grep -E 'lines 700>')")"
# 手動 doc-lint(--all): 一覧と残数、未使用の猶予（設定エラー（理由なしのエントリ）があるので終了コードは 1）
set +e
out="$(python3 "$TOOL" --all 2>&1)"; rc=$?
set -e
check "--all exits 1 on the grace config error" 1 "$rc"
check "--all lists grace files" 2 "$(grep -cE '^  (a|b)\.md: .*grace: lines' <<<"$out")"
check "--all grace remaining count" 1 "$(grep -c 'doc-lint: grace: 2 file(s) remaining' <<<"$out")"
check "--all reports unused grace entry" 1 "$(grep -c 'matches no Markdown file in scope: unused-\*.md' <<<"$out")"
check "--all shows blocking status" 1 "$(grep -c 'doc-lint: blocking on since 2027-03-01' <<<"$out")"
export DOC_LINT_NOW=2027-06-01
commit_msg "$WORK/nomsg"
check "grace within cap stays unblocked after t>=90" 0 "$(grep -c 'a.md: .*BLOCK' <<<"$err")"
# 標準上限に収まったファイルの猶予は削除を促す
mkbody a.md 100
git add -A
pre_commit
check "grace: fits the standard limits, remove the entry" 1 "$(grep -c 'a.md: .*fits the standard limits' <<<"$err")"
rm .doc-lint.toml
git add -A

# 廃止した exempt_size は効かない: 大きなファイルはブロックされ、エラーも毎回出る（無音の回避にならない）
printf 'exempt_size = ["a.md", "b.md", "c.md", "d.md"]\n' > .doc-lint.toml
mkbody a.md 700
git add -A
commit_msg "$WORK/nomsg"
check "removed exempt_size: a.md still blocked" 1 "$(grep -c 'a.md: .*\[BLOCK\]' <<<"$err")"
pre_commit
check "removed exempt_size: error shown every time" 1 "$(grep -c "'exempt_size' is removed" <<<"$err")"
rm .doc-lint.toml
unset DOC_LINT_BLOCK_START DOC_LINT_NOW
cd "$REPO"

# --- グローバルフック経由: 警告が出ても commit が成功する ---
HREPO="$WORK/hookrepo"
mkdir -p "$HREPO" "$WORK/bin"
git -C "$HREPO" init -q
cd "$HREPO"
git config user.name t; git config user.email t@example.com
git config core.hooksPath "$ROOT/git/hooks"
cat > .pre-commit-config.yaml <<'YAML'
repos: []
# gitleaks detect-private-key detect-dotenv
YAML
# pre-commit コマンドは偽物(成功するだけ)を PATH 先頭に置く
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/pre-commit"; chmod +x "$WORK/bin/pre-commit"
export PATH="$WORK/bin:$PATH"
python3 -c "print('line\n' * 250, end='')" > big.md
git add -A
: >| "$DOC_LINT_LOG"
set +e
out="$(git commit -q -m 'docs: big' -m 'Doc-Lint-Override: テスト' 2>&1)"; rc=$?
set -e
check "commit succeeds despite warnings" 0 "$rc"
check "hook printed warning" 1 "$(grep -c 'doc-lint (warn only)' <<<"$out")"
check "log has warning and override rows" 4 "$(wc -l < "$DOC_LINT_LOG" | tr -d ' ')"
# ブロックが有効なら commit-msg フックが commit を止める。Override で通り、理由が残る
git config hooks.skip-policy-check false
python3 -c "print('line\n' * 700, end='')" > huge.md
printf -- '---\ndescription: ok\n---\n' | cat - huge.md > huge2.md && mv huge2.md huge.md
git add -A
: >| "$DOC_LINT_LOG"
export DOC_LINT_BLOCK_START=2027-03-01 DOC_LINT_NOW=2027-06-01
set +e
out="$(git commit -q -m 'docs: huge' 2>&1)"; rc=$?
set -e
check "hook: blocked commit fails" 1 "$rc"
check "hook: block message shown" 1 "$(grep -c 'doc-lint: commit blocked' <<<"$out")"
check "hook: nothing was committed" 1 "$(git log --oneline | wc -l | tr -d ' ')"
set +e
out="$(git commit -q -m 'docs: huge' -m 'Doc-Lint-Override: 長い手順書' 2>&1)"; rc=$?
set -e
check "hook: override commits" 0 "$rc"
check "hook: override reason is logged" 1 "$(cut -f7 "$DOC_LINT_LOG" | grep -c '長い手順書')"
unset DOC_LINT_BLOCK_START DOC_LINT_NOW
# skip-policy-check: 検査はしないが、スキップした commit を逸脱ログに残す
git config hooks.skip-policy-check true
: >| "$DOC_LINT_LOG"
printf 'more\n' >> big.md; git add -A
set +e
out="$(git commit -q -m 'docs: again' 2>&1)"; rc=$?
set -e
check "skip-policy-check: commit succeeds" 0 "$rc"
check "skip-policy-check: no doc-lint output" 0 "$(grep -c 'doc-lint' <<<"$out")"
check "skip-policy-check: one log row" 1 "$(wc -l < "$DOC_LINT_LOG" | tr -d ' ')"
check "skip-policy-check: row has repo, check name and staged .md count" $'hookrepo\t-\tskip-policy-check\t1\t-' "$(cut -f2- "$DOC_LINT_LOG")"
check "skip-policy-check: row has 6 columns" 6 "$(awk -F'\t' '{print NF}' "$DOC_LINT_LOG")"
out="$(python3 "$TOOL" --all 2>&1)"
check "--all shows skip-policy-check is on" 1 "$(grep -c 'hooks.skip-policy-check is ON in this repository.*skipped commits logged: 1' <<<"$out")"
git config hooks.skip-policy-check false
check "--all is quiet about skip when off" 0 "$(python3 "$TOOL" --all 2>&1 | grep -c 'skip-policy-check')"
git config hooks.skip-policy-check true
# 月次集計（--inventory）にも、スキップが有効なリポジトリを出す
inv="$(python3 "$ROOT/scripts/measure-doc-size.py" --inventory --root "$HREPO" 2>&1)"
check "inventory lists skip-policy-check repos" 1 "$(grep -c 'skip-policy-check enabled.*: hookrepo' <<<"$inv")"
git config hooks.skip-policy-check false
inv="$(python3 "$ROOT/scripts/measure-doc-size.py" --inventory --root "$HREPO" 2>&1)"
check "inventory: none when off" 1 "$(grep -c 'skip-policy-check enabled.*: none' <<<"$inv")"

if ((FAILURES > 0)); then
  echo "$FAILURES failure(s)"
  exit 1
fi
echo "all passed"
