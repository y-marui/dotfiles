---
description: GitHub MCPの書き込み失敗時のghへの切替、複数PRの連続マージ前の確認、延期Issueのon holdラベルの手順。PR・Issueを作成・更新・マージする前に読む。
---

# GitHub PR・Issue 操作の追加手順

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する詳細手順。
共通規約の安全制約と commit・push の承認条件は引き続き適用する。

## When GitHub MCP write tools do not execute

GitHub MCP の `create_pull_request` 等、書き込み系ツールが対話フォームを表示するだけで
実行されない環境（Claude Code デスクトップアプリの Code タブ等）がある。
フォームが表示されたが実行結果が返らない・ユーザーから見えないと言われた場合は、
そのツール呼び出しを繰り返さず `gh` CLI に切り替える

## Merging several PRs in sequence

複数の PR を順にマージする際、後続の PR が先にマージした PR と同じ定数・fixture・CI 設定等を共有している疑いがあれば、
GitHub の `mergeable: MERGEABLE` は three-way merge が可能というだけで動作保証ではない。
ブランチを最新の base まで更新し（`gh api .../update-branch` 等）、CI を再実行して確認してからマージする

## The on hold label for postponed issues

前提条件が整うまで延期・凍結する Issue には、`on hold` ラベルを付ける（`y-marui/*` 管理下のリポジトリ共通）。
ラベルがなければ作成する（色 `C5DEF5`、説明 `Postponed until a precondition is met`）。
延期の理由と再開の条件は Issue にコメントで残す
