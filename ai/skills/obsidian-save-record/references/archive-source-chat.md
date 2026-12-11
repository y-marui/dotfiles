---
description: obsidian-save-recordでRecord保存後に元のChatGPT会話をアーカイブする条件と手順。アーカイブを実行する前に全文読む。
---

# Archive the source ChatGPT conversation

`obsidian-save-record`の「Archive the source ChatGPT conversation」の本文。

Recordと保存対象の画像・添付を保存し、全文・発話順・相対リンクを検証した後、元のChatGPT会話を標準でアーカイブする。Knowledge・Project・Tarot・Zoteroから本skillを使う場合も同じ条件を適用し、当該依頼の成果物すべての保存・検証を終えてから実行する。

- 判定は保存対象の可視本文・画像・添付について行う。原本JSON・Markdown・補足と保存結果の発話順・内容・実体・相対リンクを照合し、問題がなければ追加確認を求めずアーカイブまで進める。CLIの`ok: true`、`status`、`issueCount`だけで完了・未完了を決めない。
- 本文・保存対象添付の欠落や未復元、原資料と保存結果の未解決の不一致、書き込み・検証失敗、対象同定不能がある場合はアーカイブせず、保存できた範囲と理由を報告する。具体的な欠落の疑いを、単なる未確認として無視しない。
- `visible-summary`（表示可否未確認の思考要約）と一律の`verification`（元画面未照合）は、それだけでは本文欠落やアーカイブ停止の根拠にしない。未確認範囲をSourceに残し、完全な画面再現を保証しない。明示的に保存を求められた要素、または取得資料から可視と確認できる要素が欠けていれば停止条件に含める。
- 取得不具合は[共通手順のIssue引き継ぎ](exported-chat.md#report-acquisition-problems)に従って拡張機能側へ記録する。Issue化は欠落の解消ではなく、保存対象が欠けている間はアーカイブしない。
- 現在の保存依頼で参照された元会話だけを対象にする。タイトルだけで同定せず、参照URL・会話IDと原資料の一致を確認する。ZIPだけで元会話を一意に特定できない場合も実行しない。既存Recordや過去の保存会話を一括アーカイブしない。
- 利用可能な公式ツールでChatGPT会話のアーカイブを行う。Codex appでは`set_thread_archived`へ`source: "chatgpt"`、対象の`threadId`、`archived: true`を明示する。Codex taskや実行中の保存作業チャットを誤って対象にしない。
- ツールの成功結果を確認してから「アーカイブ済み」と報告する。既にアーカイブ済みならそのままにし、解除や削除をしない。手段がない・失敗・結果不明なら保存成果物を維持し、「保存済み／アーカイブ未完了」と理由を分けて報告する。Computer Use・画面キャプチャ・人への操作依頼へ切り替えない。
- commit・pushはアーカイブの前提にせず、別途の明示依頼がある場合だけ行う。
