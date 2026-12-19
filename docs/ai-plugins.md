---
description: Claude Code の plugin を user・local scope のどちらに置くかの方針と、Claude Code と Codex の公式の直接連携
---

# AI Plugins

## Plugin Placement

Claude Code の plugin は、全 repo で使うものだけを user scope に置き（`plugins.json` が正本）、
言語・種別に依存するものは repo ごとの local scope に置く。優先順位は local > project > user で、
local scope は各 repo の `.claude/settings.local.json`（gitignore 対象）に `enabledPlugins` として入る。

| 置き場所 | plugin | 対象 |
|---------|--------|------|
| user（有効） | `security-guidance`、`claude-md-management`、`context7`、`codex`（OpenAI 公式） | 全 repo |
| user（無効） | `claude-code-setup` | 普段は無効。使う repo だけ local scope で有効にする（下記） |
| local | `pyright-lsp` | `python-*` と `20*-lab` |
| local | `swift-lsp` | `swift-*` |
| local | `frontend-design` | `web-*`（`web-preprint-publish-tracker`・`web-sendaicmc`・`web-sendaicmc-members`・`web-ymarui`） |
| local | `typescript-lsp` | `web-sendaicmc-members` |
| local | `claude-security` | `web-preprint-publish-tracker`・`web-sendaicmc-members` |
| local | `skill-creator` | `dotfiles`・`dotfiles-private`・`workspace-sendaicmc`・`web-sendaicmc`（skill を作る・直す repo） |

- `claude-code-setup` は読み取り専用の提案 plugin。user scope に入れて `settings.json` の `enabledPlugins` を
  `false`（無効）にしておく。使いたい repo だけ `claude plugin enable -s local claude-code-setup@claude-plugins-official`
  で有効にし（local が user の無効を上書きする）、終わったら `claude plugin disable -s local ...` で戻す。
  実行中のセッションには反映されないので、有効化後は新しいセッションか `/reload-plugins` を使う。
  `plugins.json` に宣言しているため、新しい Mac で `dots claude apply` すると有効状態で入る。
  続けて `claude plugin disable -s user claude-code-setup@claude-plugins-official` を実行する。
- `claude-security` は、コード全体を調べるため利用量が大きい。必要なときだけ実行する。設定項目 `live_view`
  は、スキャン中にプラグインのコードがプロンプト・対象ファイル・Claude Code の設定を読む。有効にするかは
  各端末で `/plugin configure claude-security@claude-plugins-official` で決める。
- `skill-creator` は skill の作成・改善・評価の公式 plugin。`optimize-ai-skills` は、一般原則を
  これに任せ、動作を変えない最適化の約束だけを持つ。Codex は同名の標準 skill を使う。
- `claude-md-management` の `/revise-claude-md` は `CLAUDE.md` を直接書き換える。この環境の
  `CLAUDE.md` は `@./AI_CONTEXT.md` を import するだけなので使わず、読み取り中心の
  `claude-md-improver` による点検だけに使う。
- local scope は端末・repo 固有で、新しい Mac や clone では再現されない。公式の再現手段は、
  repo に commit する `.claude/settings.json` の `enabledPlugins`（project scope）で、`*-template` repo に
  入れると新規 repo に引き継げる。ただし clone しただけでは導入されず、各 clone で
  `claude plugin install -s project <plugin>` が要る。公式には種別ごとのプロファイルや一括適用・
  差分検出の機能はない。まだ project scope へは移していない（未実施）。
- `dots claude diff`・`apply`・`prune` は user scope の plugin だけを対象にし、local・project scope の
  plugin は宣言との差分にも削除にも含めない。

## Codex Integration

GitHub 経由（PR コメント・GitHub App）ではなく、双方向とも公式の直接連携を使う。

- Claude Code から Codex: OpenAI 公式 plugin `codex@openai-codex`（`openai/codex-plugin-cc`）。
  `/codex:review --base main`、`/codex:adversarial-review`、`/codex:rescue` を使う。ローカルの
  `codex` CLI と認証を使い、レビューの対象はローカルの git 差分（PR 番号は取れない）。
  `setup --enable-review-gate` は有効にしない。open issue が多く（app-server の孤立プロセス等）、
  不安定なときは `codex review --base main`（CLI）で代替する。
- Codex から Claude Code: Anthropic 公式の `claude mcp serve` を、Codex の MCP `claude-code` として
  [`ai/codex/mcp/servers.json`](../ai/codex/mcp/servers.json) に宣言している。Claude Code の個別ツール
  （Read・Edit・Bash 等）がそのまま公開されるため、承認モードを確認して使う。
- `codex mcp-server`（Claude Code から Codex を MCP で呼ぶ旧方式）は OpenAI が廃止済みで、使わない。
- Google・Microsoft に、同種の公式実装は確認できなかった。非公式のものは採用しない。
- PR 経由の merge 前レビューの規則は [`AI_CONTEXT.md`](../AI_CONTEXT.md) の AI Tool Assignments にある。
