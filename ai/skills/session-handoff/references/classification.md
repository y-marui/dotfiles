---
description: session-handoff Step 2の分類表（情報の性質ごとの記録先）とProject Home更新条件。Step 2の実行前に全文読む。
---

# Step 2: 情報の分類と記録先

`session-handoff`の「Step 2: Classify what emerged this session」の本文。

情報の性質ごとに記録先を分ける。1箇所に混在させない。**agentの長期memory（`~/.claude/projects/.../memory/` 等）は最後の手段であり、既定の置き場所ではない** — 下記の順で先に他の置き場所を検討し、どれにも当てはまらないと確認できた場合のみ長期memoryを使う。

| 情報の性質 | 記録先 |
| --- | --- |
| このプロジェクトに固有の仕様・設計判断・手順・制約、または「なぜこうなっているか」という背景（他プロジェクトとの関係・共有元リポジトリの存在なども含む） | プロジェクトの `AI_CONTEXT.md`（または `CLAUDE.md`/`AGENTS.md` が import する先）や `docs/`。「メタ情報っぽいから」「個人的な文脈だから」を理由に long-term memory へ逃がさない — 将来そのプロジェクトを読む人・AI の理解を助けるなら docs の役割。構成はプロジェクトの `DOCS_STRUCTURE.md` 相当の指示に従う |
| 特定プロジェクトに限らない、ユーザーの作業スタイル・恒久的な指示・Computer Use・CLI/Coding/GitHub運用フィードバック | まず `~/.ai/AI_CONTEXT.md`（常時読む対話・安全・ツール選択の原則）、`~/.ai/AI_CONTEXT_COMPUTER_USE.md`（ブラウザ・GUI操作）、`~/.ai/AI_CONTEXT_CLI.md`（CLI・Coding・リポジトリ・Git/GitHubの作業ルール）に書けないか検討する。頻度の低い手順は本文を増やさず、dotfilesの`ai/references/`へ置き、`AI_CONTEXT_CLI.md`末尾のDetail Referencesの表に読むトリガーを足す。これらは dotfiles 管理下でユーザー自身が全プロジェクト共通で使う恒久contextなので、Claude の long-term memory より優先する |
| 上記どちらにも当てはまらない、Claude自身の運用にのみ関わる情報（ユーザー自身のcontextファイルに書くには細かすぎる／Claude固有の挙動に関する事項） | 実行中のagentが対応し、ユーザーが明示的に保存を求めた場合だけ長期memoryに保存する。保存不可または基準が不明な場合は保存せず、ユーザーへ報告する |
| 未完了のTODO・バックログ・調査中の仮説・実装チェックリスト | GitHubのIssue/Sub-issue/Project。リポジトリに `TODO.md` 等の一時ファイルとして残さない |
| 一意に対応付けられたコードProjectの現在地、重要な横断判断、解決していない問い、代表的な次の一手、安定した外部参照 | Obsidian Project Home。技術的な設計・実装・設定・テスト・復旧手順の正本はコードリポジトリのdocsに残し、同じ詳細を複製しない |
| まだ結論のない個人的な考え・比較・検討 | 対応するProject Homeの`Open questions`。Projectに属さない未分類の考えはObsidian Inbox。複数Projectにまたがる提案は`status: proposed`のDecision |
| その日に意味のある節目・判断・振り返り | Obsidian Daily。細かな実装ログは残さず、必要な日だけ1〜3項目を目安に追記する |
| 次にどこから再開するか（対象ブランチ・ファイル・直前の判断） | git自体（コミットメッセージ、ブランチ名、必要なら記述的なstashメッセージ）。恒久ドキュメントにもmemoryにも書かない |

- プロジェクトがdev-charter相当の指針を導入している場合は、その「一時情報はIssue、恒久情報はdocs」区分に従う。導入していない場合も同じ区分を既定とし、プロジェクト固有のルールがあればそちらを優先する。
- プロジェクトdocsを更新する前に、プロジェクトのAI_CONTEXT系ファイルが指定する参照順序・命名規則を確認する。
- 既存のagent長期memoryを見つけた場合、その内容が実際には上記いずれか（プロジェクトdocsまたはグローバルcontext）に属するなら、この機会に移管して重複を解消する（該当プロジェクトのセッションでは、次回セッションで気づいた際にも同様に扱う）。
- 該当する記録先が存在しない、またはどちらに書くべきか不明な場合は、推測で新規ファイルを作らずユーザーに確認する。

Project Homeは、解決済みの対応付けがあり、Current state・Open questions・重要判断・代表的なNext action・安定リンクのいずれかが実際に変わる場合だけ更新する。日付・PR番号つきの経過（merge、デプロイ、確認の結果）はProject HomeのNext actionsに溜めず、`<project>-changelog.md`へ追記する。Changelogが未作成の単体ファイルProjectでは、Project Homeと一緒に`<project>/`フォルダへ移してから作る（vault側`docs/vault-architecture.md`の規約。移動は`vault-move-notes.py`でリンクを書き換える）（`-changelog`・`CHANGELOG*.md`は`doc-lint`のサイズ検査の対象外）。コードのPRやIssueが閉じただけでは`status: completed`にしない。Project Outcomeが満たされ、ユーザーが完了を明示した場合だけ変更する。
