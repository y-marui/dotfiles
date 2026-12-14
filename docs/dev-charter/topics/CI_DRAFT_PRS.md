---
description: "CI Policy（lite 版）の Draft PRs 節を分離したファイル。draft PR で実処理の job をスキップする条件、集約の gate を意図的に失敗させる理由、ready_for_review の扱いを定める。CI に draft PR の扱いを入れるときに読む"
read_when: "CI のワークフローに draft PR の扱い（job のスキップ・gate の失敗）を組み込むとき"
---

# Draft PRs

> CI Policy（[CI_POLICY.md](CI_POLICY.md)）の「Draft PRs」節を分離したファイル（lite 版）。

lite は「Require a pull request before merging」を OFF にする運用（[Branch Protection](CI_BRANCH_PROTECTION.md)参照）
だが、PRを経由する場合は full と同じくdraft PRの扱いに従う：`ready_for_review` を
`on.pull_request.types` に加えた上で、`security` に draft スキップの `if:` を付ける。
**`gate` はスキップせず、draft では実行して失敗させる**（skipped の必須チェックは合格と同じに
扱われ、draft への push と ready 化が重なると draft 時の skipped が残ってマージ可能に見える
ため。詳細は full 側の
[Draft PRs](https://github.com/y-marui/dev-charter/blob/full/topics/CI_DRAFT_PRS.md)、
[Issue #209](https://github.com/y-marui/dev-charter/issues/209)）。`gate` の先頭に次の step を置く：

```yaml
      - name: Fail on draft PRs
        if: github.event_name == 'pull_request' && github.event.pull_request.draft
        run: |
          echo "::error::draft PR: tests were not run. Mark the PR ready for review."
          exit 1
```

デフォルトの `pull_request` トリガーは `opened`/`synchronize`/`reopened` のみで
`ready_for_review` を含まないため、これを忘れると draft 解除時に再実行されず、古い
（未評価の）ステータスのまま残ってしまう。

`.github/workflows/dev-charter-check.yml` も同様に、`check` は draft でスキップし、`gate`
は draft で失敗させる（[Version Check (CI)](../README.md#version-check-ci) 参照）。`check-charter.yml` が作成する
`update-charter` PR も Draft で始まるため、この `ready_for_review` は更新 PR にも必須である。

PR を開いた後に修正が続く場合は、draft に戻して修正をまとめ、ローカルで検証してから ready に
する（draft の間は CI が走らない）。AI エージェントが作る PR は最初から draft で開く。
draft の PR でも自動レビュー（`@codex review`、`@copilot review`）は動く。

**依存ロックファイル（`uv.lock` 等）は skip 対象に含めない。** ロックファイルの更新は
依存パッケージのバージョン変更そのものであり、実際に lint/test/build を回して初めて
壊れていないか確認できる。
