---
description: CLI・コーディング作業の規約（安全、commit・push の承認、開発・GitHub 規則）。ターミナル操作やコード変更の前に全文読む。
---

# AI Instructions for CLI and Coding Work

## Scope

`AI_CONTEXT.md` を先に読み、次のいずれかを行う場合にこのファイルを全文読む。
ターミナル・シェルの使用、コードや管理対象ファイルの作成・変更、Git リポジトリや GitHub の Issue・PR・Actions の操作、build・test・lint・依存関係・ツール設定、その他の開発作業。

コマンド出力・シェルの規約は、プロジェクトレスの調査や個人ファイル操作を含むすべてのターミナル操作に適用する。
Git・GitHub・コーディングの規約は該当する作業にだけ適用する。
通常の会話、説明、文章作成、開発に関係しない調査には適用しない。
矛盾時は `AI_CONTEXT.md` を優先する。

## Safety for Coding and Repositories

シークレット・認証情報をコードや管理対象ファイルに書かない。
`git commit`/`push` 等で `--no-verify`（`commit` の `-n` 含む）は使わない。
pre-commit フックのエラーは無視・回避せず原因を修正する。
shell の git wrapper 関数（`dotfiles/shell/zshrc`）でも禁止済みだが、回避され得るため明記する。

## Commit and Push Authorization

ユーザーから明示的に指示された時だけコミットし、作業完了後に自動でコミットしない。
commit と push は別の操作として扱い、commit の依頼だけでは push しない。
「push して」「PR を作成して」など、リモートへの反映を含む依頼がある場合に push する。

## Session Closeout

`/compact`の前の区切りには`session-handoff`、セッションを終えるには`session-finish`を使う。
どちらも、記録の整理に加えて、区切りのついた作業のcommit・push・PR・mergeまでを呼び出しの承認として行う
（CI緑・レビュー解決済み・自分のPR、のときだけ。満たさなければ止めて報告する）。
`session-finish`は、さらにサブセッションとこのセッションのarchive、`git-sweep --all`、
実機・環境への反映（プロジェクトの Post-merge 宣言）を行う。
どちらもユーザーが明示的に呼び出したときだけ使い、手順と承認範囲はその skill に従う。
プロジェクトで実機反映が要る場合は、`AI_CONTEXT.md`等に Post-merge（コマンド・反映先・条件）を宣言する。

## Core Development Rules

詳細は下表の `dev-workflow.md` を、該当する作業の前に読む。

- 出力が多いコマンドは、利用可能なら `run-quiet` でラップし、終了コードと警告・エラーを確認する。
  副作用のある操作は出力確認だけを目的に再実行しない。
  commit 時の doc-lint 警告は見えず、ブロックが有効だと commit が止まる（回避は commit メッセージの `Doc-Lint-Override: <理由>`）ため、Markdown を変更したら commit 前に `doc-lint` を実行して直す
- 開発作業の開始時は、`obsidian-project-home --repo <repository-root>` が使えれば解決し、終了コード `0` の場合だけ読む。
  それ以外は推測・新規作成をせず進める。
  正本はリポジトリの docs と Issue
- git worktree は ghq のルート（`ghq root`、通常は `~/src`）の配下に作らない。
  ghq が worktree を別リポジトリとして数え、`ghq status` に二重に出るため。
  置き場所は `~/worktrees/<repo>/<branch のスラッグ>`（ghq の外）にする。
  使い捨ての worktree はセッションのスクラッチパッドでもよい。
  詳細は `workspace-and-mcp.md` の `#worktree-location`
- コード変更を伴うタスクの前に `git fetch` する。
  `git pull`/`merge` は clean で変更を壊さないと確認してから行う
- 作業ブランチは、PR レビューが必要な規模・影響の場合だけ作る。
  それ以外は現在のブランチで作業し、commit を指示されたらまず試み、フックが拒否したら理由を確認する
- PR 作成前・push 前に `.github/workflows/` を確認し、関連する lint・build・test をローカルで実行する。
  できない検証は理由と未確認範囲を報告する。
  private リポジトリでは、使用OSのrunner変数・登録と、各jobの`runs-on`（再利用workflowの入力を含む）も確認する（手順は `github-rare.md` の `#actions-billing-errors`）
- PR の出し方は承認の状況で決める（詳細は `dev-workflow.md` の「Draft PRs and Redundant CI Runs」）。
  基本は作業ブランチへの push だけにする。
  AI の判断だけでは足りず人間の確認が要る場合は draft PR にする（ただし、まず確認を取り、PR を出す前に解決しておく）。
  merge の承認がすでにあるときは、draft にせず通常の PR を出し、CI を確認してそのまま merge する。
  「push して PR を作って」だけでは merge の承認にならない。承認が明示されていなければ、通常の PR を出す前に
  「merge まで進めてよいか」を聞いて承認を得る。承認が得られない・未確認の間は draft にする
  レビュー対応はまとめて push し、自動レビュー依頼のためだけに ready にしない

## GitHub

PR・Issue の作成前に `.github/` のテンプレートを確認し、あれば従う。
詳細は下表の `github-operations.md` と `github-pr-operations.md` を、該当する作業の前に読む。

- PR・Issue の操作は GitHub MCP を優先し、不可なら `gh` CLI を使う。
  Web UI から直接作成・更新・マージしない。
  `gh` 未認証なら `gh auth login -h github.com` を案内する。
  書き込み系ツールが対話フォームを表示するだけで実行されない場合は `gh` に切り替える（詳細は下表）
- マージは merge commit を標準とし、squash・rebase は明示された場合のみ。
  `git subtree pull --squash` を含む更新 PR（`update-charter` 等）は、`git-subtree-split` の記録が
  履歴から消えて次回の更新が基点を失うため、squash・rebase にせず必ず merge commit でマージする
- 関連 issue は PR 本文に `Fixes #123`/`Closes #123`（自動クローズ）か `Refs #123`（関連付けのみ）でリンクする

## Commit Messages

Conventional Commits 形式（`feat:` 新機能、`fix:` バグ修正、`chore:` ビルド・設定、`docs:` ドキュメント、`refactor:` リファクタリング）。

## macOS App Uninstall

Mac のアプリをアンインストールするときは、次の順で扱う。

- brew で入れたものは `brew uninstall`（cask は `--cask`）を使う。
- brew 以外は、アプリ本体と `~/Library` 内のバンドル ID 一致ファイルを `trash` でゴミ箱へ移す。
  `rm` は使わない。持ち主が不明なファイルは残して報告する。
- root 所有などで `rm` や `sudo` でしか消せない場合は、手を出さず、ユーザーに AppCleaner での削除を依頼する。

## zsh Caveats

この環境の zsh は `noclobber` が有効で、`cat > file` は既存ファイルの上書きに失敗する。
既存ファイルの更新は Write/Edit ツールで行い、シェルでは `>|` を使う。
他の挙動は下表の `cli-environments.md` を読む。

## Detail References

使う場面が限られる手順は `references/` に置く。
次の作業の前に、該当する節だけ全文読む。

| 作業 | 読む場所 |
| --- | --- |
| Project Home、fetch、PR 要否・draft PR、ドキュメントと TODO の記録先・公開リポジトリに載せない運用情報、コーディングスタイル（ShellCheck・SwiftLint・ruff / black・`$HOME`・依存更新）、`run-quiet` | `dev-workflow.md` |
| PR のコンフリクト解消、マージ後のブランチ整理、Issue の作成（assignee・言語）、自動レビュー対応、クローズ済み Issue、アカウント対応表 | `github-operations.md` |
| GitHub MCP の書き込みがフォーム表示だけで実行されない、複数 PR の連続マージ、Issue の延期（`on hold`） | `github-pr-operations.md` |
| 大規模な開発の開始、別リポジトリの大規模な作業、git worktree の作成、MCP・ツール連携の登録 | `workspace-and-mcp.md` |
| zsh の `noclobber`（上書きリダイレクト） | `cli-environments.md` の `#zsh-overwrite-and-noclobber` |
| zsh の `cd`・`rm`・`cp`・`log` の挙動 | `cli-environments.md` の `#zsh-interactive-prompts-and-auto-ls` |
| zsh で複数値を反復する（暗黙分割に頼らず配列かリテラル） | `cli-environments.md` の `#zsh-word-splitting` |
| Mac/iOS ネイティブアプリ・Alfred Workflow の UI 検証（ユーザーが行う） | `cli-environments.md` の `#native-app-verification` |
| iOS Simulator の操作・確認 | `cli-environments.md` の `#ios-simulator-moved-to-device-hub` |
| Warp のラッパー由来のコマンド実行エラー | `cli-environments.md` の `#warp-command-wrappers` |
| Windows（Git Bash）・WSL・Windows ホストへの ssh、空の標準入力での `python -` | `windows-wsl.md` |
| App Store Connect の登録・提出準備 | `app-store-connect.md` |
| SSH Host エイリアスのリモートで `gh` が default remote エラー | `github-rare.md` の `#gh-default-repository-with-ssh-host-alias` |
| Copilot の PR レビュー依頼 | `github-rare.md` の `#copilot-review-latency` |
| GitHub Actions の課金エラー | `github-rare.md` の `#actions-billing-errors` |
| repo-status の再生成・更新 | `github-rare.md` の `#repo-status` |
| 新規リポジトリの作成（public/private・テンプレート） | `github-rare.md` の `#new-repository-creation` |
| 多数のリポジトリへ同じ PR を一括で出す（ready 化を数個ずつずらす） | `github-rare.md` の `#bulk-pr-ready-conflicts` |
| 規約レビュー、dev-charter の引用元の変更把握 | `github-rare.md` の `#documentation-section-and-dev-charter` |

このファイルがシンボリックリンク経由の場合は、リンクの実体である `AI_CONTEXT_CLI.md` のディレクトリを基準に `references/` を解決する。
参照先を読めない場合は、その制約を報告し、未確認の手順を推測して実行しない。
