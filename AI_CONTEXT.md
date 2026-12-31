---
description: dotfiles リポジトリの AI 向けコンテキスト（参照順序、環境、運用ルール、変更時の注意）。このリポジトリで作業する前に全文読む。
---

# dotfiles — AI Context

## Reference Order

AI はタスク開始時に以下の順で参照する:

1. [README.md](README.md)（概要・セットアップ）
2. [DEVELOPING.md](DEVELOPING.md)（ビルド・実装規約・命名規則）

必要に応じて以下を参照する（順不同）:
- [CONTRIBUTING.md](CONTRIBUTING.md)（PR・Issue ルール）
- [docs/architecture.md](docs/architecture.md)（環境・モジュール・コンポーネント構造）
- [docs/specification.md](docs/specification.md)（コマンドの動作定義）
- [docs/project-management.md](docs/project-management.md)（docs と Issue・Project の責務境界）

## Applied Charter Principles

憲章参照: [docs/dev-charter/CHARTER_INDEX.md](docs/dev-charter/CHARTER_INDEX.md) でトピックを特定してから該当ファイルのみ読む（`docs/dev-charter/` は `git subtree` 導入、直接編集禁止）。

### Charter Lookup

作業の着手前に、次のいずれかに該当するか確認する。該当する場合は、編集の前に手順に従う。

- CI/ワークフロー・依存関係・ライセンス・PR/ブランチ運用を変更する
- 判断に迷う、または憲章に関係する不明点がある

1. `docs/dev-charter/CHARTER_INDEX.md` で該当トピックのファイル（原則 1〜2 件）を特定し、そのファイルだけ読む
2. 参照後にユーザーへ提案・確認を行う

## AI Tool Assignments

- 標準担当の正本: `docs/dev-charter/AI_COLLABORATION_RULES.md`（AI Tool Responsibilities、Rules for Multi-AI Usage）
- 設計・仕様・CI・AI コンテキストの構成に影響する PR は、main へのマージ前に下表の担当が最終差分を確認する。
  通常の文書のみの変更、typo、依存関係の追従更新、main への直接 push はこの PR レビューの対象外。
  AI の運用規則を変える文書はレビュー対象に含める。

| 実装・修正担当 | レビューの依頼先と手順 |
| --- | --- |
| Claude Code | 公式プラグイン `codex@openai-codex` から Codex に依頼する。通常は `/codex:review --base main`、設計・仕様の変更は `/codex:adversarial-review --base main` を使う |
| Codex | [Claude Code 連携](docs/ai-plugins.md#codex-integration)で Claude Code に読み取り専用のレビューを依頼する |
| GitHub Copilot | コード変更は Codex がレビューする |

- PR の目的、変更範囲、最新の base と head、テスト結果、未確認事項を渡す。ローカルの base が古ければ更新するか、最新のリモート追跡ブランチを指定する。
  依頼ごとのユーザー確認は不要。PR コメント `@codex review` は投稿せず、`setup --enable-review-gate` は有効にしない。
- 実装した AI だけで最終確認を済ませない。担当が利用できない場合は人間に確認を依頼する。
  指摘を受けて修正した箇所は再確認を受け、担当と結果を PR 本文に 1〜2 行で残す。
- レビューとマージ承認は別に扱う。ユーザーが明示的にマージを依頼した場合は、その範囲で指摘の解決と必須 CI の成功を確認してからマージする。
- 大学関連のリポジトリ（`2017-hayashi-lab`・`2022-fukami-lab` 等）のコードを送る前に、
  グローバルの `AI_CONTEXT.md` の Institutional AI Use に従って入力可否を確認する

## Read Before Changing

- `bin/`・`scripts/` の追加・変更: [docs/os-implementation-policy.md](docs/os-implementation-policy.md) を全文読んで従う
  （macOS / Raspberry Pi 向けは zsh / bash / sh、Windows 向けは PowerShell でネイティブに実装する）
- Zellij・`ssh` ラッパー: [docs/zellij-ssh-wrapper.md](docs/zellij-ssh-wrapper.md) の「Implementation Rules」
- ファイル・ディレクトリの追加・移動、shell 設定、zprezto: [docs/repository-layout.md](docs/repository-layout.md)
- コマンド（`make`・`dots`）: [docs/commands.md](docs/commands.md) の「Rules When Changing Commands」（動作定義は [docs/specification.md](docs/specification.md)）

## Secret Management Rules

- ローカル専用設定は `~/.zshrc.local` または `host/<hostname>.zsh`（gitignore 対象）に書く
- Git の user 情報等は Private Gist で管理（`~/.gitconfig.d/` にシンボリックリンク）
- `make private` でprivateリポジトリを取得・更新し、`links.conf` のリンクを自動設定

## Notes When Making Changes

- `main` に直接 push 可能。typo、依存関係定義（Brewfile 等）の追従、memory・コンテキストの移管、既存ドキュメント・skill の軽微な更新、
  回帰テスト付きの既存スクリプトのバグ修正は、ブランチを切らなくてよい。
  新規スクリプト・新規 skill の追加、既存 skill の大規模改修、プロジェクト全体構造（AI コンテキスト階層等）の refactoring は、PR 経由で統合する
- 既存ファイルを変更する前に `make check` を実行する
- `~/.gitconfig.local` の内容をリポジトリ内ファイルにコピーしない
