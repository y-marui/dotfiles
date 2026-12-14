---
description: "GitHub Actions の CI 設計の規約（lite 版）。ワークフロー・job の命名、全 job を集約する gate job、経路フィルタ、同時実行の取り消し、draft PR の扱い、成果物の保持、Dependabot、lite 専用の Ruleset（Bypass Actor の必要性と既存採用先の移行を含む）と必須ステータスチェックを定める。CI を新設・変更するときに読む"
---

# CI Policy (lite)

full と共通の内容（job 設計・concurrency・cost optimization 等）を含む。branch
protection のみ lite 専用の設定に差し替えている。full 側の詳細は
[CI_POLICY.md（full）](https://github.com/y-marui/dev-charter/blob/full/topics/CI_POLICY.md)
を参照。

## Naming Convention

| 対象 | 規則 | 例 |
|---|---|---|
| ワークフローファイル名 | 機能を表す小文字 + ハイフン | `ci.yml`, `charter-check.yml` |
| ワークフロー `name` | タイトルケース、短く端的に | `CI`, `Dev Charter` |
| job ID | 小文字スネークケース | `lint`, `test`, `build` |
| job `name` | タイトルケース。追加説明が必要な場合は括弧付きで補足 | `Lint`, `Test`, `Test (pytest)`, `Build`, `Security scan (pre-commit)` |

### Standard Job Names

| job ID | `name` | 用途 |
|---|---|---|
| `security` | `Security scan (pre-commit)` | pre-commit によるシークレット検知・静的解析 |
| `lint` | `Lint` | コードスタイル・フォーマット検査 |
| `test` | `Test` / `Test (pytest)` など | ユニットテスト・インテグレーションテスト |
| `build`（任意） | `Build` | ビルド成果物の生成、またはインストール可能性の検証 |
| `gate` | ワークフロー自身の `name`（例：`CI`、`Dev Charter`） | 全 job の集約ゲート（後述）。必ず存在する |

`gate` は全 job の集約点として必ず最後に配置し、その `name` はワークフロー自身の `name`
（トップレベルの `name:`）と同じ文字列にする。Branch Protection（Ruleset）の必須ステータス
チェックには常にこの値（例：`ci.yml` なら `CI`）を登録する（`Build` ではない）。job 名に
`build` を使うのは、実際にビルド成果物を作る job（任意・実体のあるビルドがない場合は省略）だけ。

1リポジトリに複数のワークフローファイルがある場合（`ci.yml` と `dev-charter-check.yml` の
併用など）、各ワークフローの `name:` は互いに異なる値にする。`gate` の `name` をワークフロー
自身の `name` と一致させる規則により、複数の `gate` が同じチェック名を報告して Ruleset 上で
衝突する事態を自然に避けられる。

## Job Design

**CIのjob構成とRuleset設定を分離し、Ruleset管理を最小化する。**

- 集約ゲート `gate` job を必ず最後に配置し、`needs` で全依存を定義する
- 実体のあるビルド作業がある場合は `build` job を用意し、`gate` の `needs` に含める
- 単一job（lint/test 相当すら分けない極小プロジェクト）でも `gate` は省略しない。
  ビルド・検証の実処理をそのまま `gate` の中で行ってよい。lite 採用先はこの単一job
  構成（`security` job だけ、または `security` を `gate` に統合した最小構成）が多い
- Ruleset設定：ワークフロー自身の `name`（`gate` job の `name` と一致）のみ指定

この方針により、job を増減しても Ruleset の変更が不要になる（`gate` の `name` はワークフロー
自身の `name` に固定されており、job 構成の変更とは独立しているため）。

### `gate` Is a Gate, Not Just a `needs` Aggregation

> **注意（過去の誤り）:** 以前このドキュメントは、集約 job（当時は `build` という名前
> だった）について「いずれかの job が失敗すると skip され、マージ不可になる」と説明して
> いたが、これは誤り。GitHub の Ruleset / Branch Protection の `required_status_checks` は、
> 必須チェックが **`skipped` で完了した場合はブロックしない**（`failure` の場合のみ
> ブロックする）。集約 job が `needs: [security, lint, test]` のみで暗黙の `if: success()`
> に依存していると、依存 job が失敗したときに集約 job 自体は `skipped` として完了し、
> Ruleset 上は「必須チェックを満たした」と扱われて **失敗したままマージできてしまう**。
> 2026-08 に実際の運用で発覚した。

正しい実装は、`gate` を **常に実行するゲート job**（`if: always()`）にし、`needs.*.result`
を明示的に検査して `failure`/`cancelled` があれば自身を `failure` として終了させる。

```yaml
gate:
  name: CI   # ワークフロー自身の name: と同じ値にする
  needs: [security]   # lint/test/build 等があれば追加
  if: always()   # draft でも実行する（下の Draft PRs 参照）
  runs-on: ubuntu-latest   # ゲートは判定のみなので常に最安ランナーでよい
  steps:
    - name: Fail on draft PRs
      if: github.event_name == 'pull_request' && github.event.pull_request.draft
      run: |
        echo "::error::draft PR: tests were not run. Mark the PR ready for review."
        exit 1
    - name: Verify required jobs succeeded
      run: |
        for result in "${{ needs.security.result }}"; do
          if [ "$result" != "success" ]; then
            echo "::error::a required job did not succeed (got: $result)"
            exit 1
          fi
        done
```

### Cost Optimization (Path Filtering)

`docs/**` や `*.md` のみの変更（例：`git subtree pull` による dev-charter 更新、README
の修正）で `lint`/`test`/`build` のような高コストな job を持つ場合は、[dorny/paths-filter](https://github.com/dorny/paths-filter)
で変更内容を判定し job-level の `if:` でスキップする（full 側の
[CI_POLICY.md（full）の Cost Optimization](https://github.com/y-marui/dev-charter/blob/full/topics/CI_POLICY.md#cost-optimization-path-filtering)
にテンプレートあり）。`security` job（pre-commit）は安価な上、pre-commit 自身が変更ファイルに
応じて各フックを自動スキップするため、job 単位でのフィルタは不要。lite 採用先は
`security` だけの単一job構成が多く、その場合はこの節自体が不要（スキップすべき高コストな
job が無いため）。

macOS ランナー等、単価の高い job を持つ場合は、full 側の
[Runner Billing](https://github.com/y-marui/dev-charter/blob/full/topics/CI_POLICY.md#runner-billing)
（macOS は Linux の実質約 10 倍、job ごとに分単位で切り上げ）に従う。

### Concurrency (Cancel Superseded Runs)

同じブランチ/PRに素早く連続でpushすると、古いrunが完走するまで新しいrunと並行して
走り続け、Actions分・実時間を無駄に消費する。ワークフローのトップレベルに以下を追加し、
同一ワークフロー・同一refで新しいrunが始まったら古いrunを自動キャンセルする：

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

キャンセルされたrunは `cancelled` として終了するが、Ruleset の必須ステータスチェックは
常に最新commitのrunの結果だけを見るため、マージ可否の判定には影響しない。デメリットが
ないため、全ワークフローファイル（`ci.yml`・`dev-charter-check.yml` 等）に一律で追加する。

### Draft PRs

draft PR での job のスキップと gate の扱い。本文は [CI_DRAFT_PRS.md](CI_DRAFT_PRS.md) に分離した。

### Artifact Retention

| 対象 | 保持期間（目安） |
|---|---|
| PR | 短期（例：7日） |
| main | 長期（例：30日） |

## Dependabot

Dependabot の version updates の設計（対象エコシステム・既定値・対象外・検証）。本文は [CI_DEPENDABOT.md](CI_DEPENDABOT.md) に分離した。

## Branch Protection (Ruleset)

main ブランチの Ruleset と必須ステータスチェックの設計。本文は [CI_BRANCH_PROTECTION.md](CI_BRANCH_PROTECTION.md) に分離した。

## Status Check Configuration

Rulesetの「Require status checks to pass before merging」でチェックを追加する際は、**名前とソースの両方を正しく指定**する。

**チェック名：**
GitHub Actions のステータスチェック名は、job の **`name` フィールドの値**（`gate` の場合、
ワークフロー自身の `name:` と同じ値。例：`CI`）で決まる。job ID（`gate`）ではないため注意。

```yaml
name: CI   # ワークフロー自身の name:

jobs:
  gate:
    name: CI   # ← Rulesetに登録する名前はこの値。ワークフローの name: と一致させる
```

job `name` を省略した場合は job ID がチェック名になる（例：`gate`）。

**ソース（Source）：**
チェック名を入力後、**ソースを `GitHub Actions` に指定する**（"Any source" のままにしない）。
"Any source" にすると、他の外部 CI サービスや手動操作でも条件を満たせてしまう。

Rulesetの設定画面では以下のように表示される：

```
Check name:  CI
Source:      GitHub Actions
```

集約ゲート job の `name` は説明を追加せず、常にそのワークフロー自身の `name:` と同じ値にする。個別 job の表示名は必要に応じて説明を追加してよい。
