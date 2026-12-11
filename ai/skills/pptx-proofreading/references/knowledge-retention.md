---
description: "PPTX 校正の終わりに、再利用できる判断知識を共通原則と SKILL.md のどちらへ記録するかの基準"
---
# Retain durable proofreading knowledge


- DOCXとPPTXに共通するレビュー原則は `../_proofreading-common/review-principles.md`（skillルート基準。このファイルからは `../../_proofreading-common/review-principles.md`） に追加する。
- PPTXだけの安全な作業規則・実装手順は親の `SKILL.md`（`../SKILL.md`）に追加する。
- 特定の文書種別だけに関わる内容レビューの観点は skillルートの `references/<domain>.md`（このディレクトリ内の `<domain>.md`）に追加する。
- 文書またはフォルダ固有の規則は、共通なら `PROOFREADING.md`、PPTXだけなら `PROOFREADING.pptx.md` に追加する。
- コンテキストの記録・引き継ぎをユーザーが依頼した場合は、`pptx-proofreading-handoff` に従う。一回限りのデッキ内容、一時的な作業状態、推測的な結論、今回だけに限定されたユーザー指示は永続化しない。
