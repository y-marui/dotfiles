---
description: "CI Policy（lite 版）の Branch Protection (Ruleset) 節を分離したファイル。lite 専用の Ruleset の設定値、Bypass Actor が必要な理由、既存採用先の移行、必須ステータスチェックの設定を定める。Ruleset を新設・変更するときに読む"
read_when: "採用先に GitHub の Ruleset と必須ステータスチェックを設定・変更するとき"
---

# Branch Protection (Ruleset)

> CI Policy（[CI_POLICY.md](CI_POLICY.md)）の「Branch Protection (Ruleset)」節を分離したファイル（lite 版）。

**確認場所:** GitHub リポジトリ → Settings → Rules → Rulesets

Classic branch protection（Settings → Branches）ではなく **Ruleset** を使う。既存に Classic
branch protection が設定されている場合は削除し、下記の Ruleset を新規作成する（Classic と
Ruleset の使い分けの詳細は full 版の
[GITHUB_SETTINGS.md（full）](https://github.com/y-marui/dev-charter/blob/full/topics/GITHUB_SETTINGS.md)
の「Existing Ruleset Check」を参照）。

> **注意:** 「Require status checks to pass before merging」を ON にすると、「Require a
> pull request before merging」の ON/OFF に関わらず直接pushにも適用される。新規にpushする
> commitはpush時点でまだそのSHAに対する成功ステータスが存在しないため、bypassなしでは
> **直接pushそのものがブロックされてしまう**（`push` トリガーのCIも、ステータスが記録
> されるのはpush受理後になるため間に合わない）。「direct push許容」と「必須ステータス
> チェック」は、下記のようにオーナーをbypass actorにしない限り両立しない。

## Content

「Require a pull request before merging」は **OFFのまま**にして直接pushの余地を残しつつ、
リポジトリオーナー（実質1名の個人開発を想定）を bypass actor として登録する。bypassの
目的は「PR必須を免除する」ことではなく、**「Require status checks」が直接pushをブロック
してしまう副作用を、オーナーの分だけ打ち消す**こと。

```
Name: main-protection
Target: main
Enforcement: Active

Rules:
☐ Require a pull request before merging   （OFFのまま。直接pushを許可する）
☑ Require status checks to pass before merging
  └ Status checks: CI (GitHub Actions)
  └ Status checks: Dev Charter (GitHub Actions)   ← dev-charter-check.yml を導入している場合
☑ Block force pushes
☑ Restrict deletions

Bypass list:
  Repository admin — Bypass mode: Always
```

> **注意:** full 版のRulesetにある「Require conversation resolution before merging」は
> lite では設定できない。この設定は GitHub API 上 "Require a pull request before merging"
> のパラメータとしてのみ存在し、そのルール自体が「変更は必ずPR経由」を強制する一部のため、
> 「Require a pull request」をOFFにする lite の設計とは技術的に両立しない。lite では
> 会話解決の強制を諦め、direct push の余地を残すことを優先する。

full 版との差分は「Require a pull request before merging」をOFFにする点、「Require
conversation resolution before merging」を設定しない点、bypass actor（Repository admin,
mode: Always）を追加する点。

```json
{
  "actor_id": 5,
  "actor_type": "RepositoryRole",
  "bypass_mode": "always"
}
```

`actor_id: 5` は Repository admin ロール（個人リポジトリでは実質オーナー本人）。
`bypass_mode: "always"` は「この Ruleset のあらゆる制約を常にバイパスできる」ことを意味する
（full 版の[CI_BRANCH_PROTECTION.md（full）の Bypass Actor](https://github.com/y-marui/dev-charter/blob/full/topics/CI_BRANCH_PROTECTION.md#bypass-actor-repository-admin)
にある `bypass_mode: "pull_request"`（PR経由のマージ時のみ必須チェックをバイパスできるが
直接pushは引き続き禁止）よりも広い権限である点に注意）。

## Why a Bypass Actor Is Necessary

Ruleset自体には「直接pushは許可しつつ、PRを使う場合だけCIを必須にする」という中間モードは
存在しない。「Require a pull request before merging」をOFFにしても、他のルールが自動的に
直接pushへ適用されなくなるわけではなく、`Require status checks` は直接pushにも適用され続ける。
そして新規commitには push時点で成功ステータスが存在しないため、この設定単体では
**オーナーの直接pushすら拒否されてしまう**（上記の注意参照）。

そこで、オーナーだけを bypass actor（mode: always）にすることで、「オーナーは直接push
を含めて自由に運用できるが、それ以外（将来の共同作業者・Dependabot・`update-charter`
自動PR等）がPRを経由する場合は `Require status checks` が実際に効く」という状態を作る。
オーナー自身がPRを経由する場合も、bypass権限によりCI未通過のままマージすることは技術的
には可能だが、通常はCIグリーンを確認してからマージする運用とする。`pull_request` ルール
自体を持たないため、会話解決の強制はオーナー・非オーナーいずれについても働かない
（上記の注意参照）。

## Migration for Existing Adopters

Classic branch protection（`enforce_admins`・`required_conversation_resolution` 等）を
既に設定している採用先は、上記 Ruleset（オーナーのbypass actor登録を含む）への移行が
別途必要になる。
