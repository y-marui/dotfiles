---
description: "CLI 作業の環境別手順。iOS Simulator、zsh 組み込みの `log`"
---
# CLI Environment Procedures

`AI_CONTEXT_CLI.md` から、該当する作業時だけ参照する詳細手順。
共通規約の安全制約と commit・push の承認条件は引き続き適用する。

## iOS Simulator Moved to Device Hub

このマシンのXcodeには独立した`Simulator.app`が存在しない（`/Applications/Xcode.app/Contents/Developer/Applications/`自体がない）。シミュレータの画面は**「Device Hub」**という別アプリに統合されている（Xcodeメニューの `Open Developer Tool` → `Device Hub`、またはアプリ一覧から直接起動）。`xcrun simctl boot`/`install`/`launch` 等のCLIコマンド自体は従来どおり動作し、Device Hubを開けば起動済みのシミュレータ画面が表示される。`open -a Simulator`は失敗するので使わない。

## zsh Builtin `log`

`log` は zsh の組み込みコマンドで、macOS の統合ログ（`/usr/bin/log`）を隠す。
`log show` や `log stream` は `too many arguments` で失敗する。
ログを見るときは `/usr/bin/log` とフルパスで呼ぶ
