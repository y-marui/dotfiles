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
- [docs/specification.md](docs/specification.md)（コマンドの動作定義）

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
- 設計・仕様・CI・AI コンテキストの構成に影響する変更を PR 経由で main に merge する前は、Codex のレビューを受ける。
  docs のみ・typo・依存関係の追従的な更新、課金で Codex が止まっている場合、main への直接 push は対象外とする
- 依頼は Claude Code から公式プラグイン `codex@openai-codex`（`dots claude apply` で導入）で行う。
  ブランチを checkout して `/codex:review --base main`、設計・仕様に踏み込む変更は
  `/codex:adversarial-review --base main`。ローカル差分が対象なので push 前に実行できる。
  PR コメント `@codex review` は投稿しない。上記の対象のレビューは、依頼ごとのユーザー確認は不要
- 結果は PR 本文に 1〜2 行で残す。`setup --enable-review-gate` は利用量を食うため有効にしない
- 大学関連のリポジトリ（`2017-hayashi-lab`・`2022-fukami-lab` 等）のコードを送る前に、
  グローバルの `AI_CONTEXT.md` の Institutional AI Use に従って入力可否を確認する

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

macOS / Raspberry Pi 向けは zsh / bash / sh、Windows 向けは PowerShell でネイティブに実装する。
他 OS 向け実装のラッパー呼び出しの禁止、`*.cmd` シム、`bin/` の OS 別分離、両 OS の対応関係（parity）と例外は、
`bin/`・`scripts/` を追加・変更する前に [docs/os-implementation-policy.md](docs/os-implementation-policy.md) を全文読んで従う。

## Zellij Auto-Attach and SSH Wrapper

挙動の説明は [docs/zellij-ssh-wrapper.md](docs/zellij-ssh-wrapper.md)を参照する。実装で守る点（起動条件、Windows、
バージョン固定と更新時の確認、`ssh` ラッパー）は同ファイルの「Implementation Rules」にあり、Zellij・`ssh` ラッパーを変更する前に全文読んで従う。

## Directory Structure and Responsibilities

ディレクトリ構成と各責務、`shell/` 配下の各ファイルに書くもの・書かないもの（`profile` は sh 互換構文のみ等）は
[docs/repository-layout.md](docs/repository-layout.md) にある。ファイルやディレクトリを追加・移動する前、shell 設定を変更する前に読む。

## Documentation and Task Management

完成後も参照する設計・運用・復旧は `docs/` に残し、進捗・期限・ブロッカー・調査途中の情報は GitHub Issue・Project で管理する。
仕様・ルール・構成を変えたときは、同じ作業内で関連ドキュメント（`AI_CONTEXT.md`・`README.md` 等のルートファイルを含む）を更新する。
公開リポジトリのため、実機固有のホスト名、IP アドレス、鍵情報、不要なサービス構成は Issue・Project・docs に載せない。

詳細な責務境界、引用元、整合性確認条件は `docs/project-management.md` を参照する。

## Secret Management Rules

- ローカル専用設定は `~/.zshrc.local` または `host/<hostname>.zsh`（gitignore 対象）に書く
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

- `main` に直接 push 可能。typo、依存関係定義（Brewfile 等）の追従、memory・コンテキストの移管、既存ドキュメント・skill の軽微な更新、
  回帰テスト付きの既存スクリプトのバグ修正は、ブランチを切らなくてよい。
  新規スクリプト・新規 skill の追加、既存 skill の大規模改修、プロジェクト全体構造（AI コンテキスト階層等）の refactoring は、PR 経由で統合する
- 既存ファイルを変更する前に `make check` を実行する
- `~/.gitconfig.local` の内容をリポジトリ内ファイルにコピーしない
