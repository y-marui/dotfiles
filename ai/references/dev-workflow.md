---
description: "開発作業の手順。Project Home、コーディングスタイル、git worktree の置き場所、App Store Connect の登録"
---
# Development Workflow Procedures

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する詳細手順。

## Project Home

Git リポジトリで開発作業（調査・変更・Issue/PR 対応）を始めるときは、`obsidian-project-home` が使えるなら `obsidian-project-home --repo <repository-root>` で Project Home を解決する。
終了コード `0`（一意）の場合だけ、その Current state・Next actions・Decisions・Open questions を読んでから着手する。
`session-handoff` が Project Home に残した現在地を、次のセッションが拾うための読み込み側の規約。

- 終了コード `3`（なし）・`4`（重複）・`5`（不正）、コマンド未導入、vault 未取得の場合は、本文検索による推測・新規作成をせず、そのまま進める（報告は必要な場合だけ）。
  開始時の解決は読み取り専用で、作成しない
- 対応する Project Home がない新規リポジトリは、作業のあと `session-handoff` の中で `obsidian-project-home ensure --repo <repository-root>` を使って作る。
  作成が許されるのは resolver 設定の `auto_create_owners` に挙げたオーナー（`y-marui`、`fukami-lab-sot`）のリポジトリだけで、他者のリポジトリには作らない。
  作られるのは雛形（未記入）なので、`session-handoff` が内容を埋める。
  作成しても commit・push はしない
- Project Home は要約と判断の記録であり、技術的な正本はリポジトリの docs と Issue。
  食い違う場合はリポジトリ側を正とし、Project Home の古い記述は指摘する
- 読み取りだけで、vault の変更や commit は伴わない。
  ユーザーの依頼と無関係な Project を読み込まない（解決できた対象リポジトリのものだけ）

## Coding Style

- Python: ruff / black 準拠、新規プロジェクトは 3.11 以上。
- 依存関係は必要に応じて既存 lockfile に基づき同期・インストールする。
  バージョン更新（`uv sync --upgrade`、`npm update` 等）は、依頼された保守作業か、タスク遂行に更新が必要な具体的根拠がある場合に限定する

## Worktree Location

git worktree を ghq のルート（`ghq root`、通常は `~/src`）の配下に作らない。
ghq は `.git` がファイルの worktree もリポジトリとして列挙するため、親リポジトリと別に数えられ、`ghq status` に二重に出る。

- 置き場所は `~/worktrees/<repo>/<branch のスラッグ>`（ghq の外。`/` は `-` に置き換える）。
  例: `git worktree add -b fix/foo ~/worktrees/dotfiles/fix-foo origin/main`
- セッションだけで使う使い捨ての worktree は、スクラッチパッドに置いてもよい
- アプリが自動で作る worktree も、ghq 配下に作られる設定なら置き場所を変える
- 作業が済んだら、統合済みのものから `git worktree remove` で取り除く（dirty なら残す）

## App Store Connect Registration

新しいアプリの登録や、バージョンの提出準備で App Store Connect に入力するときは、
`~/.identity/app-store-connect.yaml`（dotfiles-private で管理）の値を使う。App Review の連絡先、
サポート窓口、著作権の表記、サポート・プライバシーポリシー URL の規則が入っている。
値は個人情報なので、ユーザーが依頼した App Store Connect の入力以外に使わず、チャットや
リポジトリに複写しない。ファイルがない、または値が足りない場合は、推測せずユーザーに確認する。
