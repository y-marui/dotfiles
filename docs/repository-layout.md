---
description: dotfiles リポジトリのディレクトリ構成と責務、shell 設定ファイルごとの書くもの・書かないもの、zprezto の扱い
---

# Repository Layout

`AI_CONTEXT.md` の「Directory Structure and Responsibilities」「Shell File Responsibility Separation Rules」「About zprezto」から移した内容。

## Directory Structure and Responsibilities

```
dotfiles/
├── .claude/skills/ # このリポジトリ専用の skill（dots-review-drift の実体）
├── .agents/skills/ # Codex 用に上記の各 skill を相対リンクで参照
├── bin/
│   ├── unix/       # カスタムコマンド（zsh/bash、拡張子なし）— ~/.local/bin/dotfiles にリンク（Unix）
│   └── windows/    # カスタムコマンド（*.ps1 ネイティブ実装 + bareコマンド名用*.cmdシム）— 同（Windows）
├── shell/          # zsh / bash / sh 設定ファイル
├── git/            # gitconfig、gitignore_global、エイリアス
│   └── gitconfig.d/
├── terminal/       # Zellij、p10k、PowerShell 設定
├── karabiner/      # Karabiner-Elements 設定（macOS専用。詳細は docs/karabiner-rdp-jis.md）
├── ai/
│   ├── skills/     # Claude Code / Codex で共有する Agent Skills
│   ├── codex/      # Codex 固有の skill / plugin / MCP 宣言
│   ├── claude/     # Claude Code 固有の設定と skill / plugin / MCP 宣言
│   ├── copilot/    # GitHub Copilot 設定ドキュメント
├── macos/          # Brewfile、macOS defaults スクリプト
├── windows/        # WingetPin（winget一時pin宣言）
├── host/           # マシン固有設定（コミット対象外）
├── ghq/            # ghq-update の更新対象（keep-up-to-date）の宣言管理スクリプト（宣言ファイルは dotfiles-private）
├── scripts/        # install / uninstall / check / init スクリプト
├── docs/           # 設計ドキュメント
└── .github/        # GitHub / Copilot 設定
```

## Shell File Responsibility Separation Rules

| ファイル | 書くもの | 書かないもの |
|---------|---------|------------|
| `shell/profile` | PATH、全シェル共通の環境変数 | zsh/bash 固有の構文（`[[` 等） |
| `shell/zshenv` | ZDOTDIR 等、全 zsh セッションで必要なもの | 対話的な設定、エイリアス |
| `shell/zshrc` | zprezto source、エイリアス、関数、補完、ツール初期化 | ログイン時のみ必要なもの |
| `shell/zprofile` | zsh login で必要な環境変数（Homebrew PATH 等） | 対話設定 |
| `shell/zlogin` | ログイン後の処理（通常は最小限） | 対話設定 |
| `shell/zlogout` | ログアウト時の後処理 | — |
| `shell/zpreztorc` | zprezto のモジュール・テーマ設定 | zprezto 以外の設定 |
| `shell/bashrc` | bash 対話設定、`source ~/.profile` | zsh 固有構文 |
| `shell/bash_profile` | `source ~/.bashrc` のみ | それ以外 |

## About zprezto

`~/.zprezto` 本体はこのリポジトリに含めず、外部 Git リポジトリとして管理する。
`scripts/setup-prezto.sh` が初回 clone、`scripts/update-prezto.sh` が fast-forward 更新と
サブモジュール同期を担当する。Powerlevel10k は Prezto のサブモジュールを使用し、
単独ではインストール・更新しない。設定ファイルは `shell/zpreztorc` のみリンク対象。
