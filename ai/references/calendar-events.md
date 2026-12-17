---
description: "Google Calendar で予定を作成するときの規則。本人をゲスト・参加者に追加しない"
---
# Calendar Event Creation

`AI_CONTEXT.md` の Context Routing から、Google Calendar に予定を作成するときだけ参照する規則。

予定を作成するときは、ユーザー本人をゲスト・参加者として追加しない。
Google Calendar コネクタで `self_attendance` が利用できる場合は `"omit"` を明示する。
`attendees: []` だけでは本人が自動追加される場合があるため、それだけで追加を防げたと判断しない。
作成後に参加者を読み戻し、本人が追加されていないことを確認する。
