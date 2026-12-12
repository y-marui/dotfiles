---
description: 1 chat 1 作業ディレクトリの原則と、MCP 連携の登録 scope の規約。大規模な開発を始める前、別リポジトリの作業が必要になったとき、git worktree を作る前、MCP・ツール連携を登録する前に読む。
---

# 作業ディレクトリ・worktree と MCP 登録 scope

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する規約。
共通規約の安全制約と commit・push の承認条件は引き続き適用する。

## Chat and Work Directory

大規模な開発を含む作業は、1 chat につき 1 作業ディレクトリ（リポジトリ）を原則とする（並列作業や軽微な派生タスクは除く）。
別のリポジトリで大規模な作業が必要になったら、情報を Issue に移して別 chat で進める。

## Worktree Location

git worktree を ghq のルート（`ghq root`、通常は `~/src`）の配下に作らない。
ghq は `.git` がファイルの worktree もリポジトリとして列挙するため、親リポジトリと別に数えられ、`ghq status` に二重に出る。

- 置き場所は `~/worktrees/<repo>/<branch のスラッグ>`（ghq の外。`/` は `-` に置き換える）。
  例: `git worktree add -b fix/foo ~/worktrees/dotfiles/fix-foo origin/main`
- セッションだけで使う使い捨ての worktree は、スクラッチパッドに置いてもよい
- アプリが自動で作る worktree も、ghq 配下に作られる設定なら置き場所を変える
- 作業が済んだら、統合済みのものから `git worktree remove` で取り除く（dirty なら残す）

## MCP Configuration Scope

個人の恒常的なツール連携は、各エージェントの user / global scope に登録する。
特定リポジトリだけで使う連携のみ project / local scope に登録する。
登録方法や設定ファイルの所有境界は、各エージェント固有の設定文書に従う。
