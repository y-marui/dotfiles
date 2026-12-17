#!/usr/bin/env bash
# git/hooks の Git LFS フック（pre-push 等）の回帰テスト。
# git-lfs をスタブに差し替え、(1) フックが git lfs を1回だけ呼ぶこと、(2) git lfs の失敗が終了コードに伝わること、
# (3) git-lfs 未導入時に LFS 使用 repo の pre-push だけが失敗することを検証する。外部への影響はない。
set -euo pipefail

HOOKS="$(cd "$(dirname "${BASH_SOURCE[0]}")/../git/hooks" && pwd)"
FAILURES=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

check() {
  local desc="$1"; shift
  if "$@"; then echo "  ok   - $desc"; else echo "  FAIL - $desc" >&2; FAILURES=$((FAILURES + 1)); fi
}

# stub: 呼び出し回数を記録し、STUB_RC で終了する。stdin を読むと2回目以降は空になる（実物の挙動に合わせる）
STUB="$TMP/stub"; mkdir -p "$STUB"
cat > "$STUB/git-lfs" <<'STUBEOF'
#!/bin/sh
echo "$*" >> "$STUB_LOG"
exit "${STUB_RC:-0}"
STUBEOF
chmod +x "$STUB/git-lfs"

# git lfs <sub> が PATH 上の git-lfs に解決されるよう、git のラッパーを用意する
REAL_GIT="$(command -v git)"
cat > "$STUB/git" <<GITEOF
#!/bin/sh
if [ "\$1" = lfs ]; then shift; exec "$STUB/git-lfs" "\$@"; fi
exec "$REAL_GIT" "\$@"
GITEOF
chmod +x "$STUB/git"

# run_hook HOOK RC [PATH]: スタブ入り PATH でフックを実行し、呼び出し回数を CALLS、終了コードを RC_OUT に入れる
run_hook() {
  local hook="$1" rc="$2" path="${3:-$STUB:/usr/bin:/bin}"
  export STUB_LOG="$TMP/log"; : > "$STUB_LOG"
  set +e
  STUB_RC="$rc" PATH="$path" sh "$HOOKS/$hook" origin url </dev/null >/dev/null 2>&1
  RC_OUT=$?
  set -e
  CALLS=$(wc -l < "$STUB_LOG" | tr -d ' ')
}

echo "== git lfs を1回だけ呼び、終了コードを伝える =="
for h in pre-push post-checkout post-commit post-merge; do
  run_hook "$h" 0
  check "$h: 成功時 calls=1 rc=0" test "$CALLS:$RC_OUT" = "1:0"
  run_hook "$h" 2
  check "$h: 失敗時 calls=1 rc=2（握りつぶさない）" test "$CALLS:$RC_OUT" = "1:2"
done

echo "== git-lfs 未導入 =="
# git-lfs の無い PATH（stub の git だけ置く）
NOLFS="$TMP/nolfs"; mkdir -p "$NOLFS"; ln -s "$REAL_GIT" "$NOLFS/git"
PLAIN="$TMP/plain"; LFSREPO="$TMP/lfsrepo"
for d in "$PLAIN" "$LFSREPO"; do git init -q "$d"; done
echo '*.bin filter=lfs diff=lfs merge=lfs -text' > "$LFSREPO/.gitattributes"
check "LFS 不使用 repo の pre-push は素通り" bash -c "cd '$PLAIN' && PATH='$NOLFS:/usr/bin:/bin' sh '$HOOKS/pre-push' o u </dev/null 2>/dev/null"
check "LFS 不使用 repo の post-checkout は素通り" bash -c "cd '$PLAIN' && PATH='$NOLFS:/usr/bin:/bin' sh '$HOOKS/post-checkout' 2>/dev/null"
check "LFS 使用 repo の post-checkout は素通り" bash -c "cd '$LFSREPO' && PATH='$NOLFS:/usr/bin:/bin' sh '$HOOKS/post-checkout' 2>/dev/null"
check "LFS 使用 repo の pre-push は失敗する" bash -c "! (cd '$LFSREPO' && PATH='$NOLFS:/usr/bin:/bin' sh '$HOOKS/pre-push' o u </dev/null 2>/dev/null)"

echo
if [[ "$FAILURES" -eq 0 ]]; then echo "All git LFS hook checks passed."; else echo "$FAILURES git LFS hook check(s) failed." >&2; exit 1; fi
