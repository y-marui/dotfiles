---
description: "GitHub リポジトリ設定の確認ガイド（lite 版）。main への直接 push を許可する個人開発〜小規模プロジェクト向けに、直接 push と PR の使い分け、Ruleset、PR マージ設定、Actions の権限と許可アクション、Issue・PR の自動アサイン、Dependabot・Secret Scanning を gh コマンドつきで定める。Sponsors や CODEOWNERS など OSS 運用の項目は含まない。リポジトリ設定を整えるときに読む"
---

# GitHub Repository Settings (lite)

個人開発〜小規模で、`main` への直接pushを許可するプロジェクト向けの GitHub リポジトリ設定ガイド。Sponsors・CODEOWNERSなど、外部コントリビューターの受け入れやOSS運用を前提とした項目は full 版の [GITHUB_SETTINGS.md（full）](https://github.com/y-marui/dev-charter/blob/full/topics/GITHUB_SETTINGS.md)を参照する。

## AI-Driven Configuration

各セクションには `gh` コマンドまたは設定ファイルを記載している。AI がセットアップ・更新作業を行う場合は以下の方針で適用する。

- `gh` コマンドが使える場合（CLI 環境）：記載のコマンドを実行する
- `gh` が使えない場合（GitHub Copilot・ブラウザ操作など）：「確認場所」の UI パスから手動で設定する
- どちらの場合も、**設定を適用すること自体は必須**。コマンドが使えないことを理由にスキップしない

## Repository Features

**確認場所:** GitHub リポジトリ → Settings → General → Features

### Wikis

**設定値: ON（必ず有効にする）**

```bash
gh api -X PATCH repos/{owner}/{repo} -F has_wiki=true
```

### Projects

**設定値: ON（必ず有効にする）**

```bash
gh api -X PATCH repos/{owner}/{repo} -F has_projects=true
```

> Issues・Discussions は本ドキュメントで統一値を定めない（プロジェクトごとに要否が異なるため）。Sponsorships は full 版の [Sponsors (FUNDING.yml)](https://github.com/y-marui/dev-charter/blob/full/topics/GITHUB_SPONSORS.md) で統一値を定めている（テンプレートリポジトリのみ OFF、それ以外は public/private を問わず ON）。

## Direct Push vs. Pull Request

lite の運用では、変更の大部分は `main` への直接pushで完結させ、一部の大きな変更だけPRを経由する。判断に迷う場合はPRを経由する側に倒す。

| 直接pushでよい | PR経由にする |
|---|---|
| 依存関係定義ファイル・設定ファイルの追従的な更新（Brewfile、lockファイルの通常更新等） | 新規スクリプトの追加、既存スクリプトの大規模な見直し・書き換え |
| ノート・メモ・コンテキストファイルの蓄積、既存ドキュメントの軽微な修正 | 新規 Agent Skill の追加、既存 Skill の大規模改修 |
| 既存 Skill・ドキュメントの軽微なブラッシュアップ、typo修正 | プロジェクト全体構造（ディレクトリ構成、AIコンテキスト階層等）に関わる refactoring |

## Branch Protection (Ruleset)

[CI_POLICY.md（lite）](https://github.com/y-marui/dev-charter/blob/lite/topics/CI_POLICY.md)
の「Branch Protection (Ruleset)」で定義した Ruleset が正しく設定されているか確認する。

**確認場所:** GitHub リポジトリ → Settings → Rules → Rulesets

### Existing Ruleset Check

既存の設定状態に応じて対応が異なる（full 版と同じ判断基準。詳細は full 版の
[GITHUB_SETTINGS.md（full）の Existing Ruleset Check](https://github.com/y-marui/dev-charter/blob/full/topics/GITHUB_SETTINGS.md#existing-ruleset-check)参照）：

| 状態 | 対応 |
|---|---|
| `main-protection` が存在する | 下記チェックリストで内容を確認する |
| 別名（`main`・`branch-protection` 等）の Ruleset が存在する | `main-protection` に改名し、内容を確認する |
| Classic branch protection が設定されている | 削除して `main-protection` Ruleset を新規作成する（Classic は機能が限定的） |
| 何も設定されていない | `main-protection` Ruleset を新規作成する |

### Content Checklist

設定値・ルール一覧は
[CI_BRANCH_PROTECTION.md（lite）](https://github.com/y-marui/dev-charter/blob/lite/topics/CI_BRANCH_PROTECTION.md)
を参照。

確認ポイント：

- `Enforcement` が `Active` になっているか（`Evaluate` / `Disabled` は機能しない）
- Status check のソースが `GitHub Actions` に設定されているか（`Any source` にしない）
- Bypass list に Repository admin（mode: Always）が登録されているか

## Pull Request Merging

**確認場所:** GitHub リポジトリ → Settings → General → Pull Requests

### Automatically Delete Head Branches

**設定値: ON（必ず有効にする）**

PR マージ後にリモートブランチを自動削除する。マージ済みブランチが蓄積してリポジトリが汚れるのを防ぐ。

```bash
gh api -X PATCH repos/{owner}/{repo} -f delete_branch_on_merge=true
```

> 誤って削除した場合は、マージ直後に限り GitHub の "Restore branch" ボタンから復元できる。

### Allow Auto-merge

**設定値: ON（必ず有効にする）**

PR がすべてのステータスチェックを通過したとき自動マージできる機能を有効にする。Dependabot PR などの bot が作成する PR を自動処理する際に有用。

```bash
gh api -X PATCH repos/{owner}/{repo} -F allow_auto_merge=true
```

> この設定を ON にしても各 PR が自動でマージされるわけではない。PR ごとに "Enable auto-merge" を選択した場合のみ自動マージが走る。
>
> **注意:** Private リポジトリのうち、個人アカウントの通常の private リポジトリより
> 制限が強い環境（例：private Organization が所有する private リポジトリの fork）
> では、この設定が API 経由で `true` にならないことがある（エラーは返らず黙って
> `false` のまま）。[main-protection Ruleset](#branch-protection-ruleset)と同様の
> 制限で、fork 元が Free プランの Organization の private リポジトリである場合に、
> 個人アカウントが GitHub Pro でも fork が制限を引き継ぐと見られる（Ruleset の API は
> 403 `Upgrade to GitHub Pro`、Wikis も反映されない。fork 関係と挙動の一致は確認済みで、
> 因果は未確認）。該当する場合は無理に追わず、既知の制限として記録だけして先送りしてよい。

## Actions: Workflow permissions

**確認場所:** GitHub リポジトリ → Settings → Actions → General → Workflow permissions

### Workflow Permissions

**設定値:** `Read repository contents and packages permissions`（デフォルト）のまま使う。

リポジトリレベルの権限は Read only のままにしておき、書き込みが必要なワークフローでは workflow ファイル内で `permissions` を個別に指定する。

```yaml
# 例: update-version.yml でコミット・プッシュする場合
permissions:
  contents: write
```

個別指定はリポジトリのデフォルト設定より優先されるため、グローバルを変更する必要はない。

### Allow GitHub Actions to create and approve pull requests

**設定値:** dev-charter を導入するリポジトリでは **ON にする**。

`check-charter.yml` は `gh pr create` でプルリクエストを作成するため、このチェックボックスが OFF のままだとワークフローが失敗する。

```bash
gh api -X PUT repos/{owner}/{repo}/actions/permissions/workflow \
  -F can_approve_pull_request_reviews=true
```

> このチェックボックスはリポジトリ作成時にデフォルトで OFF。`check-charter.yml` を導入する際は必ず ON になっているか確認すること。

## Actions: Allowed Actions and Reusable Workflows

Actions の許可範囲と許可リストの書き方。本文は [GITHUB_ALLOWED_ACTIONS.md](GITHUB_ALLOWED_ACTIONS.md) に分離した。

## Issue / PR Auto-assign

Issue・PR の自動アサインのワークフローと設定。本文は [GITHUB_AUTO_ASSIGN.md](GITHUB_AUTO_ASSIGN.md) に分離した。

## Security & Analysis

Dependabot alerts・security updates・Secret scanning・Private vulnerability reporting の設定。本文は [GITHUB_SECURITY_ANALYSIS.md](GITHUB_SECURITY_ANALYSIS.md) に分離した。

## Exemptions from the Baseline

本ドキュメントの設定は、現在も更新・PR が発生するリポジトリに適用する。次のリポジトリは意図的に適用対象外とする。

- レガシー・メンテナンス終了の個人リポジトリ（更新も PR も発生しないため、設定を維持する意味がない）
- `CI` ジョブを報告するワークフロー（`ci.yml`）を持たないリポジトリ（プロフィールリポジトリ、ステータスダッシュボード、公開サイトなど）は `main-protection` Ruleset の対象外とする。標準の必須チェック（`CI`・`Dev Charter`）が報告されず、すべての PR・push をブロックするため。`dev-charter-check.yml` だけを持つリポジトリも同様に対象外で、この場合 `Dev Charter` チェックは動くが必須チェックにはならない（`Dev Charter` だけを必須にする変則の Ruleset は作らない）。`CI` を足す場合は、`ci.yml` と `main-protection` を一緒に導入して標準の型に戻す
- 制限が強い環境（Free プランの Organization の private リポジトリを fork した private リポジトリなど）で Ruleset・Wikis・auto-merge が使えないリポジトリは、使えない項目を既知の制限として記録し、API や UI で何度も試さない
