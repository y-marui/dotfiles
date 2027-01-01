---
description: モーニングジャーナルと英会話をRecordとして保存するときの実行プロンプト・topic・Summaryの規則。該当する会話を保存する前に読む。
---

# モーニングジャーナル・英会話の保存

`obsidian-save-record`の「Choose the filename」と「Set description and project」から移した、モーニングジャーナルと英会話に固有の規則。

## Execution prompts and topic

モーニングジャーナルの実行プロンプトが必要なら、vault の `system/prompts/morning-journal.md` を読む。

英会話の実行プロンプトは`system/prompts/english-conversation-trainer.md`。英会話Recordのtopicには`english-conversation-<theme>`を使う。元の言い間違いや会話中の訂正・補助も発話順に残し、自然な英語へ書き換えない。過去の会話に終了後レビューがある場合も保持するが、保存時に新規追加しない。復習教材は、依頼があれば対象 Vault の `.claude/skills/note-create-english-conversation-article/SKILL.md`で別の記事として作る。

## Morning journal Summary

モーニングジャーナルのSummaryでは、会話に現れた気分・関心、生活と研究の主題、研究上の観察・未解決の問い・研究アイデア・小プロジェクト案、本人が選んだ今日の行動から重要なものを短く拾う。観察と解釈、問いとアイデア、提案と決定済みの行動を混同せず、AIの提案を本人の着想・決定にしない。全項目を固定欄として設けたり、会話にない内容を補ったりせず、全文の対話はDetailed recordに保つ。
