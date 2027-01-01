# Shared agent skills

## Scope

スキルを追加するときは、まずどのリポジトリで作業を始めるかを決める。
作業場所が決まるものはそのリポジトリに置く。頻度が低くても、任意の作業中に呼び出すものは共通配布する。

| 配置先 | 担当する作業 |
| --- | --- |
| グローバル（このディレクトリ） | セッションの引き継ぎ・終了、プロジェクト文書更新、Obsidian への会話・知識・Project の保存。外部の `grilling` は `external.json` で配布 |
| dotfiles のプロジェクト内 | 設定差分、バックアップ点検、メモリ統合、スキル改善 |
| workspace-toolbox | 映画・旅行などの日常作業、美術展の登録・整形、イベント候補収集 |
| workspace-research | 研究資料の Word・PowerPoint 校正と校正規則の引き継ぎ。共通資料も同じ場所に置く |
| obsidian-vault | Record・Knowledge の整備、タロット記録、note 記事の下書き |

### Moving a skill

1. 移管先の `.claude/skills/<name>/` に実体を置く。`.agents/skills/<name>` から `../../.claude/skills/<name>` へ相対リンクを張る。名前・UI定義・参照資料・テストも引き継ぐ。
2. 相対参照、他のスキル、定期タスクの呼び出しを点検する。自動処理と共用するコードはスキルの配置から独立させる。例として美術展の定期更新は [macos/museum](../../macos/museum/) を直接使う。
3. 移管先の両方の入口とテストを確認し、移管先を先に配布する。旧実体と `naming.json` の該当項目を外し、外部宣言・クラウド宣言も確認する。ChatGPT の登録は別管理。
4. 各端末で `dots claude prune --skill-only` と `dots codex prune --skill-only` の対象を確認して整理し、`make check-skills` と新規セッションで確認する。個人側に同名の実体を残さない。

## Writing Policy

各 `SKILL.md` は、トリガー用の frontmatter `name` / `description` とMarkdown見出しを英語で書き、本文の説明・手順・判断基準は日本語で書く。コード、パス、コマンド、実際のUI文言は変えない。すべての管理対象skillにUI用の `agents/openai.yaml` を置き、`display_name` と `short_description` を日本語で書く。

Claude Code と Codex の両方で使えるグローバル skill は `ai/skills/<skill-name>/SKILL.md` として追加する。

`dots claude apply --skill-only` は `~/.claude/skills/<skill-name>`、
`dots codex apply --skill-only` は `~/.agents/skills/<skill-name>` へ、同じ実体を個別にリンクする。

ツール固有の機能や記法に依存する skill だけを `ai/claude/skills/` または
`ai/codex/skills/` に置く。共通 skill とツール固有 skill で同じ名前は使用しない。

外部・curated skillは `external.json` に `name`、`repo`、`path`、固定した `ref`、
`targets` を宣言する。`apply --skill-only` は公式skill-installerでdotfiles専用キャッシュへ
取得し、両agentから同じ実体を参照する。宣言を削除した後に両agentで
`prune --skill-only` を実行すると、管理リンクと参照されなくなったキャッシュを退避する。

## Cloud Skills

claude.aiのSkills（Capabilities）は、ローカルAgent Skillと同じ `SKILL.md` 形式で、
Bash・WebFetch・同梱`scripts/`の実行が可能なサンドボックスを持つ。
持たないのは、GUIブラウザ操作（computer use・Claude in Chrome）と、実機のローカル
ファイル・ローカル専用MCP（`gh`・`codex` 等のCLIをラップするstdio MCPサーバー等）
への依存である。これらに依存しない `ai/skills/` skillは、そのままclaude.aiのSkillとしても
登録できる可能性が高いため、専用ディレクトリへは分岐させず、`cloud.json` で登録対象を宣言する。

`cloud.json` の各エントリ:
- `name`: `ai/skills/<name>` として存在するskill名（存在しない名前はエラー）
- `synced_hash`: 直近で正常に同期できた時点の `SKILL.md` のSHA-256。未同期なら `null`
- `scheduled_tasks`: このskillを呼び出しているclaude.aiのScheduled Task名の一覧
  （なければ空配列）。ここが非空のskillは、cloud側から切り離すとScheduled Taskが
  壊れるため、`scripts/check-cloud-skill-schedule-removal.sh`（pre-commit）が
  `cloud.json` からのエントリ削除や `synced_hash` の削除をブロックする。

登録対象は `scripts/check-skills.sh` で、computer use・Claude in Chrome・ローカル
ファイル・ローカルMCP等への言及がないかを機械的に検査する。claude.ai側にはSkill作成・
更新・読み取りの公開APIがないため、実際の反映（ローカル⇔cloud間の差分検知・反映）は
ブラウザ操作が必要になり、`ai/claude/skills/sync-cloud-skills/` が担う。

cloud skillが[Private Data](#private-data)パターン（`~/.identity/<name>.yaml` 等を既定値
として読む）を併用する場合は注意する。cloud実行時はそのパスへアクセスできないため、
`scheduled_tasks` が非空のskillでこれをそのまま同期すると、無人実行時に既定値が失われる。
このため、cloud側だけファイル末尾に「Private Data (cloud-only)」節を追加して実値をまとめ、
本文中の参照文言はその節を指す1文に置き換える。cloud側のSkill本体はアカウント個人のプライベート設定でgitに乗らない
ため、実値の保持を許容する。ローカル（`ai/skills/<name>/SKILL.md`、gitで公開管理）は
`~/.identity/<name>.yaml` への参照文言のまま保ち、末尾セクションは持たせない。この形式の
同期手順・衝突判定は `ai/claude/skills/sync-cloud-skills/`（特に「Private Data: When Local
and Cloud May Diverge」）に従う。`check-skills.sh` のcloud portabilityチェックはキーワード
一致ベースのため、この依存を機械的には検知しない。

Claude Code のクラウドセッションへ skill を展開する仕組みは、claude.ai の Skills 同期とは別で、
`cloud-code.json` と `scripts/cloud-bootstrap.sh` が担う。詳細は
[Cloud sessions](../../docs/cloud-sessions.md) を参照する。

## Private Data

skill本体（判定ロジック・操作手順）は `ai/skills/`（または各ツール固有配置）に置き、
アカウント名・アカウント対応表・個人の趣味嗜好リストなど個人を特定できる情報は
skill本体に直接書かない。

- サービスのアカウント名・カレンダーIDなどのリソース識別子・ジャンル対応表など、
  固定で小規模な設定データは `dotfiles-private` に置き、`links.conf` で
  `~/.identity/<service>-*.yaml` 等の固定パスへリンクする。skillはそのパスだけを読み、
  中身のスキーマだけを前提にする（例: [workspace-toolbox](https://github.com/y-marui/workspace-toolbox) へ移した
  `bookmeter-add-want-to-read` は `~/.identity/bookmeter-accounts.yaml` を、
  `google-maps-add-saved-place` は `~/.identity/google-maps-account.yaml` を、
  同じ仕組みで読む）。
  `.example` は
  `dotfiles/templates/dotfiles-private/` と
  完全一致させ、`links.conf` / `links.conf.example` は dotfiles-private側の規約どおり
  完全一致させる（詳細は dotfiles-private の `docs/specification.md` / `DEVELOPING.md`）。
- 保存先リストの内容・読書ログ等、量が多い・頻繁に増減する個人データは
  `obsidian-vault` 側に置く。
- ログイン済みブラウザ状態にのみ依存し、アカウント選択や個人設定データを必要としない
  skill（例: workspace-toolbox の `filmarks-add-want-to-watch`）は、私有データファイルを持たなくてよい。

## Naming

特定のサービス・アプリと連携するskillは `<service>-<verb>-<object>`、特定の団体・業務ドメインを
起点に複数サービスを扱うskillは `<domain>-<verb>-<object>` の順にする。接頭辞を先頭に置き、
関連するskill同士が名前順で並ぶようにするため。コロン区切り（`service:verb`）はplugin skillの
表記（`plugin:skill`）と紛らわしいため使わない。

サービス・業務ドメインskillの `display_name` も、`<表示用接頭辞> <動作>`（接頭辞の直後は半角
スペース1つ）で始める。表示用接頭辞は日本語の定着名を優先し、自然な日本語名がないものは英語名を
使う。汎用skillはこの接頭辞規則の対象外だが、UIメタデータは必要である。

[`naming.json`](naming.json) はグローバルに配布する自作skillの種別と、サービス・業務ドメインskillの正規接頭辞を
定義する唯一の正本である。skillを追加・改名・種別変更するときは同時に更新し、
`scripts/check-skill-naming.py` と `make check-skills` で検証する。

特定のサービス・アプリや業務ドメインに紐づかない汎用skill（`session-handoff`、
`session-finish` 等）は、この接頭辞ルールの対象外とし、動詞や主題から始める従来通りの命名でよい。

## Obsidian conversation records

Obsidianの会話Recordは、対象vaultの`docs/conversation-record-format.md`を形式の正本とする。保存・整備skillは通常とPrivateの会話を全文で保持し、Knowledge・Projectへの整理と区別する。skillの責務と原資料の扱いは[Obsidian skill workflow](../../docs/obsidian-workflow.md)を参照する。

## Private Skill Declarations

外部skillの非公開な取得元は、隣接する `dotfiles-private/ai/skills/external.json` に
公開側と同じ形式で宣言する。省略可能で、公開宣言と結合して検証する。
同名の二重宣言はエラーにし、上書きしない。`ref` はコミットSHAへ固定する。
`dots claude apply --skill-only` / `dots codex apply --skill-only` で取得・配置し、
`diff` / `prune` も両宣言を参照する。`dots check` は未導入・リンク不一致に加え、固定refの更新も検知する。認証には既存のGit資格情報を使い、トークンは宣言に書かない。
スキルのassetsはスキルディレクトリ内へ同梱する。

`DOTFILES_EXTERNAL_FILE` を指定した場合はその宣言だけを使う（既存のクラウド用途）。
必要なときだけ `DOTFILES_PRIVATE_EXTERNAL_FILE` も指定して結合する。
