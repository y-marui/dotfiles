---
description: "git subtree pull で dev-charter の lite ブランチを更新した直後に、AI へ貼り付けて実行する更新手順（lite 版）。変更されたファイルだけを確認してプロジェクトに反映する Step 1 と、Update-Checklist trailer で実施済みの印を付ける Step 2 からなる。日本語（正本）と英語（参照）を併記する。lite 版を更新したときに読む"
---

# dev-charter Update Checklist (lite)

> **このファイルは正本（日本語）と参照版（英語）を併記しています。**
> **This file contains the canonical Japanese text followed by the reference English text.**

## Japanese

`git subtree pull`（`lite` ブランチ）で dev-charter を更新した後、以下のプロンプトを AI に貼り付けて実行してください。

### Step 1 — Update Changed Areas Only

```
以下のコマンドで今回の更新で変更された dev-charter のファイルを確認してください
（`git subtree pull` 直後、他のコミットの前に実行してください）：

  git diff HEAD~1 HEAD --name-only -- docs/dev-charter/

変更された各ファイルを読み、プロジェクトへの影響を確認して対応してください。

ファイル別の主な影響箇所：
- AI_TOOL_SETUP.md                         → AI コンテキストファイルを更新（AI_CONTEXT.md・各ツール設定ファイル）
- topics/GITHUB_SETTINGS.md（および GITHUB_AUTO_ASSIGN.md・GITHUB_SECURITY_ANALYSIS.md・GITHUB_ALLOWED_ACTIONS.md）→ リポジトリ設定を適用（gh コマンドが使える場合はコマンドで、使えない場合は GitHub UI から）
- topics/CI_POLICY.md（および CI_DEPENDABOT.md・CI_BRANCH_PROTECTION.md・CI_DRAFT_PRS.md）→ .github/workflows/ を確認・更新
- .github/workflows/check-charter.yml      → 呼び出し側の .github/workflows/dev-charter-check.yml を同期し、permissions を含む呼び出し条件を確認
- SECURITY_POLICY.md                       → セキュリティフック・スキャン設定を確認
- LEGAL_POLICY.md                          → ライセンスファイルを確認
- その他のポリシーファイル                  → 内容に変更があれば AI コンテキストを更新

- AI_CONTEXT.md が存在しない場合はインストールチェックリストを使うこと
- 憲章の変更がプロジェクト固有ルールと矛盾する場合は矛盾点を列挙してユーザーに確認する
- 完了後はコミットしない（ユーザーが確認してから行う）
```

> 変更ファイルに限らず全ファイルを精査したい場合は [インストールチェックリスト](https://github.com/y-marui/dev-charter/blob/lite/INSTALL_CHECKLIST.md) を使用してください。

### Step 2 — Mark the Checklist as Done

`docs/dev-charter/` だけを変更する差分は、`UPDATE_CHECKLIST` 実施の印がないと push 前フック
（`check-update-checklist`、pre-push）と CI（`check-charter.yml` の `Update checklist`）が失敗する。

- Step 1 で AI_CONTEXT・README 等を直した場合は、`docs/dev-charter/` 以外のファイルが差分に入るため、
  追加の作業は要らない
- 何も直す必要がなかった場合は、次の空 commit を同じブランチに足して push する

```
git commit --allow-empty -m "chore: confirm UPDATE_CHECKLIST" -m "Update-Checklist: done"
```

## English

After running `git subtree pull` (the `lite` branch) to update dev-charter in your project, paste the following prompt into your AI tool.

### Step 1 — Update Changed Areas Only

```
Run the following command to see which dev-charter files changed in this update
(run it right after `git subtree pull`, before any other commits):

  git diff HEAD~1 HEAD --name-only -- docs/dev-charter/

Read each changed file and update the project to reflect the changes.

Common areas affected by file:
- AI_TOOL_SETUP.md                          → update AI context files (AI_CONTEXT.md and agent config files)
- topics/GITHUB_SETTINGS.md (and GITHUB_AUTO_ASSIGN.md, GITHUB_SECURITY_ANALYSIS.md, GITHUB_ALLOWED_ACTIONS.md) → apply repository settings (gh commands if available, otherwise GitHub UI)
- topics/CI_POLICY.md (and CI_DEPENDABOT.md, CI_BRANCH_PROTECTION.md, CI_DRAFT_PRS.md) → review and update .github/workflows/
- .github/workflows/check-charter.yml       → synchronize the caller .github/workflows/dev-charter-check.yml and verify caller requirements, including permissions
- SECURITY_POLICY.md                        → review security hook and scan configuration
- LEGAL_POLICY.md                           → verify license files
- Other policy files                        → update AI context if the policy changed meaningfully

- If AI_CONTEXT.md does not exist, use the install checklist instead
- If a charter change conflicts with a project-specific rule, list the conflicts and confirm priority with the user
- Do not commit after completing (let the user review first)
```

> For a full review of all charter files (not just changed ones), use the [Install Checklist](https://github.com/y-marui/dev-charter/blob/lite/INSTALL_CHECKLIST.md).

### Step 2 — Mark the checklist as done

A diff that only changes `docs/dev-charter/` fails the pre-push hook (`check-update-checklist`) and
CI (the `Update checklist` job of `check-charter.yml`) unless it carries a sign that `UPDATE_CHECKLIST` was run.

- If Step 1 changed AI_CONTEXT, README, etc., the diff already contains files outside `docs/dev-charter/`;
  nothing more to do
- If nothing needed fixing, add this empty commit to the same branch and push

```
git commit --allow-empty -m "chore: confirm UPDATE_CHECKLIST" -m "Update-Checklist: done"
```
