---
description: "dev-charter（lite 版）の更新時の例外ケースをまとめたもの。テンプレートリポジトリから作成したプロジェクトでの手動更新、更新 PR のマージ方法（merge commit）、docs/dev-charter のみを変える更新 PR の扱いを定める。日本語（正本）と英語（参照）を併記する。dev-charter の更新で詰まったときに読む"
read_when: "git subtree pull が失敗したとき、更新の仕上げの commit が拒否されたとき、または更新 PR を作成・マージするとき"
---

# dev-charter Update Notes (lite)

> README の「Update」から分割した、更新時の例外ケースの説明。
> **このファイルは正本（日本語）と参照版（英語）を併記しています。**
> **This file contains the canonical Japanese text followed by the reference English text.**

## Japanese

> **Note（テンプレートリポジトリから作成したプロジェクト）:**
> GitHub テンプレートはファイルのみコピーし git 履歴を引き継がないため、`git subtree pull` は失敗します。
> `check-charter.yml` ワークフローがこのケースを自動検出して対処します。
> 手動で更新する場合は `git subtree pull` の代わりに以下を実行してください：
> 作業ツリーが clean であることを確認してから実行してください（`git reset --hard HEAD` は未コミット変更を破棄します）。
> ```bash
> git remote add dev-charter https://github.com/y-marui/dev-charter || true
> git fetch dev-charter
> git reset --hard HEAD
> git clean -fd docs/dev-charter/
> SPLIT=$(git rev-parse dev-charter/lite)
> rm -rf docs/dev-charter/
> mkdir -p docs/dev-charter/
> git archive dev-charter/lite | tar -x -C docs/dev-charter/
> git add docs/dev-charter/
> git commit -m "Squashed 'docs/dev-charter/' content from commit ${SPLIT}
>
> git-subtree-dir: docs/dev-charter
> git-subtree-split: ${SPLIT}"
> ```

> **注意（更新 PR のマージ方法）：** 更新 PR（`update-charter` 等）は **merge commit** でマージする。squash merge・rebase merge は使わない。`git subtree pull --squash` は merge commit の第2親に `git-subtree-dir` / `git-subtree-split` を記録し、次回の `git subtree pull` はこれを手がかりに基点を探す。squash・rebase でマージすると記録が履歴から消え、全差し替えのフォールバックになる。

> **注意（`docs/dev-charter` のみの更新 PR）：** `docs/dev-charter/` だけを変更する差分は、`UPDATE_CHECKLIST` の実施を示す印がないと push 前（pre-push）と CI（`check-charter.yml`）で失敗する。チェックリストで `docs/dev-charter/` 以外のファイルを直した場合は不要。何も直す必要がなければ `git commit --allow-empty -m "chore: confirm UPDATE_CHECKLIST" -m "Update-Checklist: done"` を足して push する。

## English

> **Note (projects created from a template repository):**
> GitHub templates copy files only — git history is not carried over — so `git subtree pull` will fail.
> The `check-charter.yml` workflow detects this automatically and handles it.
> For manual updates, use the following instead of `git subtree pull`:
> Make sure the working tree is clean first (`git reset --hard HEAD` discards uncommitted changes).
> ```bash
> git remote add dev-charter https://github.com/y-marui/dev-charter || true
> git fetch dev-charter
> git reset --hard HEAD
> git clean -fd docs/dev-charter/
> SPLIT=$(git rev-parse dev-charter/lite)
> rm -rf docs/dev-charter/
> mkdir -p docs/dev-charter/
> git archive dev-charter/lite | tar -x -C docs/dev-charter/
> git add docs/dev-charter/
> git commit -m "Squashed 'docs/dev-charter/' content from commit ${SPLIT}
>
> git-subtree-dir: docs/dev-charter
> git-subtree-split: ${SPLIT}"
> ```

> **Note (merging the update PR):** Merge update PRs (`update-charter` etc.) with a **merge commit**; never squash or rebase merge. `git subtree pull --squash` records `git-subtree-dir` / `git-subtree-split` in the second parent of its merge commit, and the next `git subtree pull` finds its base by those trailers. Squash or rebase merging drops them and forces a full re-sync fallback.

> **Note (update PRs that only touch `docs/dev-charter`):** A diff that only changes `docs/dev-charter/` fails pre-push and CI (`check-charter.yml`) unless it carries a sign that `UPDATE_CHECKLIST` was run. Not needed if the checklist changed any file outside `docs/dev-charter/`. If nothing needed fixing, add `git commit --allow-empty -m "chore: confirm UPDATE_CHECKLIST" -m "Update-Checklist: done"` and push.
