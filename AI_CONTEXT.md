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
- [docs/architecture.md](docs/architecture.md)（モジュール・コンポーネント構造）
- [docs/file-map.md](docs/file-map.md)（ファイルレベルの依存関係 ※情報が足りない・古い場合は適宜探索し、追記・更新する）
- [docs/specification.md](docs/specification.md)（コマンドの動作定義）
- [docs/ui-design.md](docs/ui-design.md)（UI 設計。本リポジトリは該当なし）

## Applied Charter Principles

憲章参照: [docs/dev-charter/CHARTER_INDEX.md](docs/dev-charter/CHARTER_INDEX.md) でトピックを特定してから該当ファイルのみ読む（`docs/dev-charter/` は `git subtree` 導入、直接編集禁止）。

このプロジェクトの開発・運用フローに直接影響する原則は、以下の各セクションに実装済み（重複転記しない）:
- ドキュメント構成（README/DEVELOPING/CONTRIBUTING/docs/）: [DOCS_STRUCTURE.md](docs/dev-charter/DOCS_STRUCTURE.md)
- AI コンテキストファイルの構成: [AI_TOOL_SETUP.md](docs/dev-charter/AI_TOOL_SETUP.md)
- Issue/Project運用: [topics/GITHUB_PROJECT_MANAGEMENT.md](docs/dev-charter/topics/GITHUB_PROJECT_MANAGEMENT.md)（→「ドキュメントとタスクの管理」節）
- セキュリティ・pre-commit: [SECURITY_POLICY.md](docs/dev-charter/SECURITY_POLICY.md)（→ `.pre-commit-config.yaml`）

### Charter Lookup

作業の着手前に、次のいずれかに該当するか確認する。該当する場合は、編集の前に手順に従う。

- CI/ワークフロー・依存関係・ライセンス・PR/ブランチ運用を変更する
- 判断に迷う、または憲章に関係する不明点がある

**全ファイルを検索せず**、以下の手順で参照する:

1. `docs/dev-charter/CHARTER_INDEX.md` を読み、該当トピックのファイルを特定する
2. 特定したファイル（原則 1〜2 件）のみを読む
3. 参照後にユーザーへ提案・確認を行う

推測で断定せず、憲章を参照してからユーザーに提案・質問する。

## AI Tool Assignments

- **使用ツール**：Claude Code、Codex、GitHub Copilot
- **標準担当の正本**：`docs/dev-charter/AI_COLLABORATION_RULES.md` の「AI Tool Responsibilities」と「Rules for Multi-AI Usage」
- **プロジェクト固有の上書き**：
  - PR 経由で main に merge する変更は、merge 前に Codex のレビューを受ける。
    課金で Codex が止まっている場合と、main への直接 push は対象外とする
  - 依頼は Claude Code から公式プラグイン `codex@openai-codex`（OpenAI 公式。
    `dots claude apply` で導入）で行う。ブランチを checkout して `/codex:review --base main`、
    設計・仕様に踏み込む変更は `/codex:adversarial-review --base main` を使う。ローカルの git 差分を読み取り専用で
    レビューするため、push 前に実行でき、PR 番号は不要
  - PR コメント `@codex review` と GitHub App `chatgpt-codex-connector` による依頼は廃止した
    （GitHub 経由の連携でエラーが多いため）。コメントを投稿しない。App 側のレビューは、
    合意後に App を外すまでは自動で走ることがある
  - 利用量を消費するが、PR merge 前のレビューは常に受ける規則なので、依頼ごとのユーザー確認は不要
    （それ以外の目的の `/codex:rescue`・`codex exec` は従来どおり、実行前にユーザーへ確認する）
  - 結果は PR 本文に 1〜2 行で残す（指摘の有無と対応）。`setup --enable-review-gate`
    （Stop フックで自動レビューを繰り返す機能）は利用量を食うため有効にしない
  - Codex から Claude Code を呼ぶ側は、公式の `claude mcp serve` を `ai/codex/mcp/servers.json` の
    `claude-code` として登録済み（`dots codex apply`）
  - 大学関連のリポジトリ（`2017-hayashi-lab`・`2022-fukami-lab` 等）のコードを送る前に、
    `AI_CONTEXT.md` の Institutional AI Use に従って入力可否を確認する

## Purpose of This Repository

macOS・Raspberry Pi・Windows の開発環境設定（シェル・Git・エディタ・ターミナル）を一元管理し、
シンボリックリンクを通じて設定を共有するための dotfiles リポジトリ。

## Environment

- OS: macOS（メイン）、Raspberry Pi OS（Linux / サブ）、Windows（サブ）
- Shell: zsh（zprezto + Powerlevel10k）— macOS / Raspberry Pi
- Shell: bash — macOS / Raspberry Pi（副）
- Shell: PowerShell（Oh My Posh）— **Windows のみ**（Windows で zsh は使わない）
- Terminal: iTerm2（macOS）、Windows Terminal（Windows）
- Terminal multiplexer: Zellij（全プラットフォーム共通）
- Mac: 複数台（ホスト名で差分管理）
- Version managers: pyenv, rbenv, nodebrew
- Editor: Vim, VSCode
- AI: Codex、Claude Code、GitHub Copilot

## Platform-Specific Setup

| プラットフォーム | インストール方法 |
|---|---|
| macOS / Linux | `make install`（内部で bash スクリプトを実行） |
| Windows | `mingw32-make install`（内部で `pwsh scripts/install.ps1` 等を実行） |

`make links` / `make check` / `make uninstall` も同様に `$(OS)` を見て
Windows では対応する `scripts/*.ps1` を、それ以外では `scripts/*.sh` を実行する
（`Makefile` 内で分岐）。隣接する `dotfiles-private` があれば、同リポジトリの
`links.conf` に宣言されたリンクも扱う。

## OS-Specific Implementation Policy

- macOS / Raspberry Pi 向けスクリプトは zsh / bash / sh でネイティブに実装する
- Windows 向けスクリプトは PowerShell でネイティブに実装する（Windows で zsh は使わない）

他 OS 向け実装のラッパー呼び出しの禁止、`*.cmd` シム、`bin/` の OS 別分離、両 OS の対応関係（parity）と例外は、
`bin/`・`scripts/` を追加・変更する前に [docs/os-implementation-policy.md](docs/os-implementation-policy.md) を全文読んで従う。

## Zellij Auto-Attach and SSH Wrapper

挙動の説明は [docs/zellij-ssh-wrapper.md](docs/zellij-ssh-wrapper.md)を参照する。実装で守る点（起動条件、Windows、
バージョン固定と更新時の確認、`ssh` ラッパー）は同ファイルの「Implementation Rules」にあり、Zellij・`ssh` ラッパーを変更する前に全文読んで従う。

## Directory Structure and Responsibilities

ディレクトリ構成と各責務、`shell/` 配下の各ファイルに書くもの・書かないもの（`profile` は sh 互換構文のみ等）は
[docs/repository-layout.md](docs/repository-layout.md) にある。ファイルやディレクトリを追加・移動する前、shell 設定を変更する前に読む。

## Documentation and Task Management

このリポジトリでは、完成後も参照する設計・運用・確認・復旧・rollbackを `docs/` に残し、
進捗、期限、ブロッカー、調査途中の候補、実装チェックリストはGitHub Issue・sub-issue・Projectで
管理する。一時的な計画ファイルや完了済みTODOをリポジトリへ残さない。

仕様・ルール・構成に変更が生じたとき、変更と同じ作業内で関連ドキュメントを更新する。対象は
`docs/` 内のファイルに限らず、`AI_CONTEXT.md`・`README.md` 等のルートファイルも含む。Issueと
docsへ同じチェックリストを重複させない。公開リポジトリのため、実機固有のホスト名、IPアドレス、
鍵情報、不要なサービス構成はIssue・Project・docsに記載しない。

詳細な責務境界、引用元、整合性確認条件は `docs/project-management.md` を参照する。

## Secret Management Rules

- シークレットは絶対にコミットしない
- ローカル専用設定は `~/.zshrc.local` または `host/<hostname>.zsh` に書く
- Git の user 情報等は Private Gist で管理（`~/.gitconfig.d/` にシンボリックリンク）
- `make private` でprivateリポジトリを取得・更新し、`links.conf` のリンクを自動設定

## Frequently Used Commands

コマンド一覧は [docs/commands.md](docs/commands.md)（`make` 表・`dots` 動詞表）、動作定義は
[docs/specification.md](docs/specification.md) を参照する。コマンドを変更する前に、変更時に外せない点
（`dots verbs` の正本、`prune`・`apply` の挙動、`doc-lint`（警告なしの除外を置かない）、`dots check`）を
[docs/commands.md](docs/commands.md) の「Rules When Changing Commands」で全文読む。

## About zprezto

`~/.zprezto` 本体はこのリポジトリに含めず、外部 Git リポジトリとして管理する。clone・更新スクリプト、Powerlevel10k、リンク対象は、
zprezto を変更する前に [docs/repository-layout.md](docs/repository-layout.md) の「About zprezto」を読む。

## Notes When Making Changes

- このリポジトリは `main` に直接 push 可能。memory/コンテキストの移管、Brewfile等の
  依存関係定義ファイルの追従的な更新、typo修正等の小さな変更、既存ドキュメント・skillの
  軽微な更新、既存スクリプトの回帰テスト付きバグ修正（実装済みのテストで動作を検証
  できる場合。例: `bin/unix/git-sweep` 等の過去の `fix:` commit群は全てmainへの直接
  commitで行われている）は、作業前にブランチを切る必要はない。新規スクリプトの追加、
  新規skillの追加や既存skillの大規模改修、プロジェクト全体構造（AIコンテキスト階層等）
  に関わるrefactoringは、ブランチを作成しPR経由でmainへ統合する（詳細は
  `~/.ai/AI_CONTEXT_CLI.md` の Scope-Based PR Requirement 参照）
- シェルスクリプトは ShellCheck を通す（`shellcheck scripts/*.sh`）
- シェルスクリプトの先頭に `set -euo pipefail` を書く
- 既存ファイルを変更する前に `make check` を実行する
- 不明な設定はユーザーに確認してから進める
- `host/` 配下はコミットしない（`.gitignore` 対象）
- `scripts/.env` はコミットしない
- `shell/profile` は sh 互換構文のみ（`[[` 不可）
- `~/.gitconfig.local` の内容をリポジトリ内ファイルにコピーしない
