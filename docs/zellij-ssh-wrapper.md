---
description: Zellij の自動アタッチ、ssh ラッパー、claude-rc の使い方、実装上の規則（起動条件・バージョン固定・Windows）
---

# Zellij Auto-Attach & SSH Wrapper

## Zellij Auto-Attach

以下の条件で起動時に自動的にZellijセッション（セッション名: ホスト名）にアタッチする。

- iTerm2から起動した場合
- SSHでリモートログインした場合（`$SSH_CONNECTION` が設定されている場合）

`NO_ZELLIJ=1` を設定するか、`ZELLIJ` が設定済みの場合はスキップされる。

WindowsではWindows TerminalまたはSSHからの最初の接続でホスト名セッションを作成し、
切断後もZellijサーバーを維持するため、同じセッションへ再接続できる。
詳細は [Windowsセットアップ](setup-windows.md) を参照。
Zellijなしで作業する場合は、Windows Terminalの `PowerShell (No Zellij)` を選ぶ。

## ssh Command Wrapper (Active Only Inside iTerm2 + Zellij)

Zellij内で `ssh` を実行するとZellijが二重になるため、iTerm2の別ペイン/タブで開くラッパーを提供している。
接続先でもZellijが自動起動する。

| コマンド | 動作 | 接続先の Zellij |
|---------|------|----------------|
| `ssh user@host` | 新規タブで接続（デフォルト） | 自動起動 |
| `ssh --same user@host` | 現在のタブを縦分割して右ペインで接続 | 自動起動 |
| `ssh --no-zellij user@host` | 新規タブで接続 | 起動しない |
| `ssh --same --no-zellij user@host` | 現在のタブを縦分割して右ペインで接続 | 起動しない |

> `--same` と `--no-zellij` は独立したフラグなので併用できる。

## claude-rc — Launching Remote Claude Remote-Control

デスクトップの ghq リポジトリを fzf で選択し、リモートの zellij 新タブで `claude remote-control` を起動する。

| コマンド | spawn モード | 説明 |
|---------|------------|------|
| `claude-rc <host>` | same-dir（デフォルト） | CWD で複数セッション共存 |
| `claude-rc <host> -w` / `--worktree` | worktree | セッションごとに git worktree を分離 |
| `claude-rc <host> -s` / `--session` | session | 1セッションのみ（終了で退出） |

- `<host>` は `~/.ssh/config` の Host エントリをタブ補完できる
- リモートの zellij セッションが起動済みである必要がある（自動アタッチで通常は起動済み）

## Implementation Rules

`AI_CONTEXT.md` の「Zellij Auto-Attach and SSH Wrapper」から移した、実装で守る点。

- 起動条件: macOS は `$TERM_PROGRAM == "iTerm.app"` または `$SSH_CONNECTION`、Raspberry Pi は
  `$SSH_CONNECTION` のみ、Windows(pwsh) は `$env:WT_SESSION` または `$env:SSH_CONNECTION`
- `NO_ZELLIJ=1` または `$ZELLIJ` 設定済みならスキップ。エディタ等のサブプロセスのシェルも条件外でスキップ
- Windowsは対話的なWindows Terminal/SSH接続でホスト名セッションを作成し、切断後もZellijサーバーを維持する。
  入力不能を避けるため`attach --create-background`やScheduled Taskによる事前作成は使わない
- WindowsのPowerShellプロファイルは`$env:SHELL`を`pwsh.exe`にし、専用設定
  `terminal/zellij/windows/config.kdl`でも`default_shell "pwsh.exe"`を明示する
- Zellijは macOS/Raspberry Pi/ネイティブWindows のすべてで`0.45.1`に固定する
- 固定する理由: Zellijは0.44.x〜0.45系で描画・内部構成が大きく変わり、同じ設定でもiTerm2で点滅する版があった
  （#31）。互換性を確認した版だけを使い、確認なしの追従で表示崩れや旧セッションとの非互換を持ち込まない。
  Homebrew等の最新追従は使わず、チェックサム検証付きの公式バイナリを固定版で入れる
- 固定の仕組み: `scripts/setup-zellij.sh`（macOS/Raspberry Pi）の`ZELLIJ_VERSION`と
  `scripts/setup-zellij.ps1`（Windows）の`$zellijVersion`に同じ版を書く。版を上げるときは両方と、
  `docs/commands.md`・`docs/setup-windows.md`・この文書の`0.45.1`を同時に更新する
- 更新PRの仕組みはない。Dependabotは公式バイナリの版を追跡できないため、上流の新リリースは
  手動で確認する（Zellijを更新する作業のとき、または表示崩れを疑うとき）。版を上げるPRでは下の手順を実施し、
  結果をPR本文に書く
- macOSのiTerm2では、0.44.xでアイドル中の全画面再描画がCSI 2026（同期出力）で囲まれず点滅した
  （#31、0.45.1で解消）。固定版を更新するときは次を確認する:
  - iTerm2の通常シェルは常にZellij内になる（`zellij attach -c ... && exit`のため、デタッチでシェルが
    終了し再attachされる）。`NO_ZELLIJ=1`はネスト起動を止めないので、外側のZellijが描画して検証にならない。
    シェルを経由せず`osascript`で`create window with default profile command "env NO_ZELLIJ=1 script -q <log> <zellij> ..."`
    のように直接起動する
  - `script`のログで`ESC[?2026h`/`ESC[?2026l`が対応して出ること、出力の大半がその内側にあること、
    本番の`config.kdl`で数分アイドルにして点滅・プロンプト断片の重複・意図しない改行がないことを見る
  - 新しいバージョンは旧バージョンと別のセッション領域を使う（旧セッションには新クライアントから接続できない）
- `ssh` ラッパー（zsh/bash/pwsh共通）は Zellij 内で新タブ（既定・`--new`）、`--same` で縦分割ペインに接続し、
  接続先では auto-attach する。`--no-zellij` は `NO_ZELLIJ=1` を渡して無効化する
