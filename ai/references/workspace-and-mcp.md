---
description: 1 chat 1 作業ディレクトリの原則と、MCP 連携の登録 scope の規約。大規模な開発を始める前、別リポジトリの作業が必要になったとき、MCP・ツール連携を登録する前に読む。
---

# 作業ディレクトリと MCP 登録 scope

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する規約。
共通規約の安全制約と commit・push の承認条件は引き続き適用する。

## Chat and Work Directory

大規模な開発を含む作業は、1 chat につき 1 作業ディレクトリ（リポジトリ）を原則とする（並列作業や軽微な派生タスクは除く）。
別のリポジトリで大規模な作業が必要になったら、情報を Issue に移して別 chat で進める。

## MCP Configuration Scope

個人の恒常的なツール連携は、各エージェントの user / global scope に登録する。
特定リポジトリだけで使う連携のみ project / local scope に登録する。
登録方法や設定ファイルの所有境界は、各エージェント固有の設定文書に従う。
