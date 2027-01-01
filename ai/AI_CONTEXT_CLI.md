---
description: CLI・コーディング作業の規約（commit・push の承認、開発・GitHub 規則）。ターミナル操作やコード変更の前に全文読む。
---

# AI Instructions for CLI and Coding Work

## Commit and Push

- 作業中は、区切りのよい単位でこまめに commit してよい。ブランチを切るかどうかは、変更の規模・影響に応じて AI が判断する。
- default branch への commit は、ユーザーから指示されたときだけ行う。
- push は commit とは別の操作とし、「push して」「PR を作成して」など、リモートへの反映を含む依頼があるときだけ行う。

## Core Development Rules

- Python パッケージはグローバル環境にインストールしない。`uv sync` や `uv pip install` で仮想環境に導入し、テスト等は `uv run` で実行する。

詳細は下表の `dev-workflow.md` を、該当する作業の前に読む。

- PR 作成前・push 前に `.github/workflows/` を確認し、関連する lint・build・test をローカルで実行する。
  できない検証は理由と未確認範囲を報告する

## GitHub

詳細は下表の `github-operations.md` を、該当する作業の前に読む。

- PR・Issue は Web UI から直接作成・更新・マージしない。
  書き込み系ツールが対話フォームを表示するだけで実行されない場合は、呼び出しを繰り返さず `gh` に切り替える
- マージは merge commit を標準とし、squash・rebase は明示された場合のみ。
  `git subtree pull --squash` を含む更新 PR（`update-charter` 等）は、`git-subtree-split` の記録が
  履歴から消えて次回の更新が基点を失うため、squash・rebase にせず必ず merge commit でマージする

## zsh Caveats

この環境の zsh は `noclobber` が有効で、`cat > file` は既存ファイルの上書きに失敗する。
既存ファイルの更新は Write/Edit ツールで行い、シェルでは `>|` を使う。
他の挙動は下表の `cli-environments.md` を読む。

## Detail References

使う場面が限られる手順は `references/` に置く。
次の作業の前に、該当するファイルを全文読む。

| 作業 | 読む場所 |
| --- | --- |
| 開発作業の開始（Project Home の解決）、コーディングスタイル、git worktree の作成、App Store Connect の登録・提出準備 | `dev-workflow.md` |
| PR のコンフリクト解消、マージ後のブランチ整理、Issue の作成（assignee・言語）、アカウント対応表、Issue の延期（`on hold`） | `github-operations.md` |
| repo-status、新規リポジトリの作成（runner 登録を含む）、多数のリポジトリへの一括 PR | `github-rare.md` |
| iOS Simulator（Device Hub）、zsh 組み込みの `log` | `cli-environments.md` |
