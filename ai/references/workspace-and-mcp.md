---
description: git worktree の置き場所の規約。git worktree を作る前に読む。
---

# Worktree

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する規約。
共通規約の安全制約と commit・push の承認条件は引き続き適用する。

## Worktree Location

git worktree を ghq のルート（`ghq root`、通常は `~/src`）の配下に作らない。
ghq は `.git` がファイルの worktree もリポジトリとして列挙するため、親リポジトリと別に数えられ、`ghq status` に二重に出る。

- 置き場所は `~/worktrees/<repo>/<branch のスラッグ>`（ghq の外。`/` は `-` に置き換える）。
  例: `git worktree add -b fix/foo ~/worktrees/dotfiles/fix-foo origin/main`
- セッションだけで使う使い捨ての worktree は、スクラッチパッドに置いてもよい
- アプリが自動で作る worktree も、ghq 配下に作られる設定なら置き場所を変える
- 作業が済んだら、統合済みのものから `git worktree remove` で取り除く（dirty なら残す）
