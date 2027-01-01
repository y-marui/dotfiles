---
description: "dotfiles の主要コマンド・フック・スクリプトの動作定義の正本。リンク、dots 各動詞、doc-lint などを機能ごとに記す"
---
# Specification

コマンド一覧は [commands.md](commands.md) を参照。ここでは主要コマンドの動作定義のみを記す。

## Install / Link

- `make install` / `make links` はシンボリックリンクの作成のみを行う（べき等。既存のリンクが正しい参照先を指していれば何もしない）
- 隣接する `dotfiles-private` が存在する場合は、同リポジトリの `links.conf` も読み込む
- `links.conf` は `platform|source|destination` の3列とし、未対応platform、絶対パス、`.` / `..`、存在しないsource、重複destinationを拒否する。設定ファイルをコードとして実行しない
- リンク先が管理外の実ファイルとして既に存在する場合は、`~/.dotfiles-backup/<timestamp>/`へ退避してからリンクする
- `make check` はリンク切れ・リンク先不一致・未リンクファイルを検出するが、修復はしない（`make links` を促す）
- `make uninstall` はdotfilesまたはdotfiles-privateを指す管理リンクだけを削除する
- macOSの`make install-macos`はリンク作成後に`dots check`監視用LaunchAgentと、美術展タスクのステータス更新用LaunchAgentを登録する
- Windows では `mingw32-make install` が `pwsh scripts/install.ps1` を呼び、PowerShell ネイティブでシンボリックリンク（`New-Item -ItemType SymbolicLink`）を作成する

## Private Repository Scaffold

- `make private-scaffold` は既定で隣接する `../dotfiles-private` を生成する。生成先が存在する場合は上書きせず失敗する
- `PRIVATE_SCAFFOLD_DIR` で生成先を変更できる
- 生成物は `.example` と説明ファイルだけを持ち、`links.conf` を作らない未有効化状態とする
- 設定完了後に `.dotfiles-private-scaffold` を削除すると、有効化済みrepositoryとして検証される
- `make private-validate` は公開側雛形との一致、必須設定、リンク対応表、private側の実行ロジック不在を検証する
- public側pre-commitは同じ検証を常時実行するが、隣接するprivate Git repositoryがない環境では成功扱いでスキップする

## dots update

以下を順に実行する（失敗しても後続は継続し、最後にまとめて結果を報告する）:

1. dotfilesをfast-forward更新。macOSでは隣接するdotfiles-privateもfast-forward更新し、ローカル変更があるリポジトリのpullはスキップ
2. インストーラーでリンクを再適用。macOSでは`dots ai update`でスキルを宣言された版へ更新し、`dots check`監視用と美術展タスク用のLaunchAgentを再登録。スキル更新に失敗した場合は警告を出して後続処理へ進む
3. zprezto をサブモジュール込みで更新
4. OS 別パッケージマネージャー（Homebrew / winget）の更新
5. `ghq-update --pull-all`でghq管理リポジトリを更新。`dots update --all`を指定した場合は
   `ghq-update --pull-all --all`になり、依存更新（uv sync --upgrade / npm update）の対象を
   `keep-up-to-date=true`のリポジトリから`.venv`または`node_modules`があるリポジトリまで
   拡張する（詳細は[git-pull-all / git-sweep / ghq-pull / ghq-update / ghq-sweep / my-hosts](#git-pull-all--git-sweep--ghq-pull--ghq-update--ghq-sweep--my-hosts)）
6. Windowsのみ、`update-wsl`でWSL内のapt系ディストリビューションのOSパッケージを更新する。
   対象は`wsl -l -q`の登録一覧から毎回取得し、`apt-get`があるものだけを更新する
   （ディストリビューションの追加・名前変更に追従。`docker-desktop`等は除外）。単体でも
   `update-wsl [--list] [distro...]`で実行できる

pipx は、各仮想環境を作成した基底 Python の実体パス・バージョンを現在の global Python と
比較する。異なる環境や Python 実行ファイルが失われた環境がある場合は、
`pipx reinstall-all --python <global Python>` で全仮想環境を作り直す。全環境が一致する
場合は `pipx upgrade-all` のみを実行する。macOSでpyenvを使用している場合は、実行場所の
`.python-version` や `PYENV_VERSION` ではなく `pyenv global` を基準にする。

## dots check Monitor (macOS)

- `com.y-marui.dotfiles-check`をユーザーLaunchAgentとして、ログイン時と1時間ごとに実行する
- plistとrunnerはdotfiles内で管理し、`~/Library/LaunchAgents/`と`~/.local/bin/`へリンクする
- `make install-macos`と`dots update`が各Macで自動登録し、`make launchagent`で手動再登録できる
- `dots check`（`--verbose`を付けない通常実行）本体が、実行の都度
  `~/.cache/dots/{check-summary,check-state,check-digest}`を原子的に保存する
  （`DOTS_CHECK_CACHE_DIR`で保存先を上書き可能）。LaunchAgent経由に限らず、
  ユーザーが直接`dots check`を実行した場合も同じキャッシュが更新されるため、
  `dots ...`コマンドで警告を手動解消した直後でも、次のシェル起動時の表示が
  古い警告のまま残ることはない。`--verbose`はこの一覧形式に合わないため
  キャッシュを更新しない
- `dots check --last` は検査も書き込みも行わず、最後に保存された日時
  （`check-state` の更新時刻を現地時間で表示）、状態、要約を読む。
  終了コードは `clean` が0、`warning` と監視側の `error` が1、
  記録がない場合や状態と要約が合わない場合は2。`--verbose` とは併用できない
- `dots-check-monitor.sh`（LaunchAgentのrunner）自体はキャッシュを書かず、
  `dots check`を呼び出した後にキャッシュの実行前後の状態を比較してmacOS通知
  だけを出す（`dots`コマンド自体が見つからずキャッシュを更新できない場合のみ、
  例外的にrunner側が直接書き込む）
- 警告内容のハッシュが変わった場合と、警告が解消した場合だけmacOS通知を出す
- 警告・エラー通知はterminal-notifier経由で出し、クリックすると`dots-check-monitor-popup`が
  `check-summary`全文をダイアログ表示する（コピー/閉じるを選択可能）。osascriptの
  `display notification`はクリック時の送信元がScript Editorに固定され空の新規スクリプトが
  開いてしまうため、terminal-notifier未導入時のみそちらへフォールバックする
- zsh起動時はキャッシュを読み取るだけで、チェック処理を同期実行しない
- macOSでは、`/etc/pam.d/sudo` が `sudo_local` を読み込み、
  `/etc/pam.d/sudo_local` で `auth sufficient pam_tid.so` が有効になっていることを検査する
- `gh`の認証状態を検査する（`gh`がある環境のみ）。ログインしていない、トークンが失効している、
  トークンに`workflow`スコープがない、macOSでトークンが`hosts.yml`に平文保存されている
  （キーチェーン保存でない）場合に警告する。ネットワーク不通など原因を判別できない失敗は
  誤検知を避けるため警告しない。macOSのSSHセッション（Windowsではsshd経由のセッション）は
  資格情報ストアを読めず必ず失敗するため検査しない。`--verbose`では、検査できた場合は
  `gh auth: ok`、`gh`未インストール・SSHセッション・原因不明の失敗でスキップした場合は
  `gh auth: skipped (理由)`と区別して表示する。Windows版（`dots.ps1`）も同じ検査を行う
  （Windowsの平文保存検査は`%AppData%\GitHub CLI\hosts.yml`を対象とする）
- 自動修復は行わない。詳細確認と手動再実行には`dots check`を使う
- `make uninstall`は確認後にLaunchAgentを解除してから管理リンクを削除する

## Museum Status Refresh (macOS)

- `com.y-marui.museum-status-refresh`をユーザーLaunchAgentとして、毎週月曜8時に実行する
- plistとrunnerはdotfiles内で管理し、`~/Library/LaunchAgents/`と`~/.local/bin/`へリンクする
- `make install-macos`と`dots update`が各Macで自動登録し、`make launchagent-museum-status`で手動再登録できる
- 実行対象は`macos/museum/museum_events.py refresh --apply`（workspace-toolbox の美術展整形スキルと共用）で、AIを一切呼び出さない
- 各グループの未完了タスクについて、今日の日付と会期からステータス絵文字（🎟️開催中 / ⏳開催前 / 🏁開催終了）をタイトル末尾に反映し、期間・開始日順に並べ替える
- メモの期間が解析できないタスクは❌を付けてリスト最後尾に送り、他タスクの更新・並べ替えはブロックしない
- ❌が1件以上あった実行ではmacOS通知を1回出す（該当タスク名と件数を含む）
- `make uninstall`は確認後にLaunchAgentを解除してから管理リンクを削除する

## dots verbs

状態を管理ファイルと突き合わせるコマンド（`dots brew|dock|shortcuts|npm|pipx|ghq|claude|codex|copilot|winget`）
が持つ動詞の標準的な意味。どの動詞をどのコマンドが実装しているか、および標準動作との違いは
[docs/commands.md](commands.md) の動詞表を正本とする。

| 動詞 | 標準動作 |
|---|---|
| `apply` | 管理ファイル → 実状態へ適用する。差分がなければ何もしない |
| `diff` | 差分を表示するだけで何も変更しない。差分があっても終了コードは 0（`dots ghq diff` も同様に、スクリプトの終了コード 1 を正常終了として扱う） |
| `sync` | 実状態 → 管理ファイル。実状態と完全一致させる（追加・削除の両方） |
| `merge` | 実状態 → 管理ファイル。追加のみで削除しない（`dots dock merge` は例外で、下記の dock を参照） |
| `prune` | 管理ファイルにない項目を削除・退避する |
| `cache` | 実状態のキャッシュを更新する（`diff` の比較基準） |

`sync` / `merge` が書き換える管理ファイルのうち、`dots commit` の自動commit対象は
[dots commit / dots push](#dots-commit--dots-push) に列挙したものだけである。

### Verb states and the verb gate

`bin/unix/_dots-verbs.sh` の動詞テーブルが、ドメイン×動詞の状態を定義する単一の正本である。
`dots help`・`dots <domain> help`・`dots verbs`・commands.mdの動詞表との整合チェック
（`scripts/check-dots-verb-table.sh`）はすべてここから導く。Windowsは `bin/windows/dots.ps1` の
`$verbSpecs`（ghq・winget）と、動詞ごとの共通オプションの表 `$verbOptions` が同じ書式で持つ。
どちらもUnix側のテーブルとの一致を `scripts/check-dots-verb-table.sh` が検証する。

| 状態 | 意味 | `dots <domain> <verb>` を実行したとき |
|---|---|---|
| `ok` | 実装済み | 通常どおり実行する |
| `na` | 意図的に存在しない（理由付き） | 終了コード0。標準出力には何も出さず、標準エラーに `N/A: dots <domain> <verb> — <理由>` を1行出す |
| `todo` | 実装予定 | エラー（終了コード1）。`未実装です` を出す |

未知の動詞は `unknown <domain> action` のエラーになる。動詞を省略すると、実装済みの動詞を
示すusageエラーになる。全ドメインの動詞の実行前に、この動詞ゲートを通す。

### Common options

| オプション | 意味 |
|---|---|
| `--no-prune` | `apply` で削除を行わず、追加・更新のみ行う |
| `--dry-run` | 何も変更せず、実行した場合の変更予定だけを表示する。`diff`（宣言と実状態の全差分）とは別で、他のオプション（`--no-prune`など）を反映した変更予定を出す |
| `--yes` | 宣言側の項目を削除する `sync` に必要（削除がなければ不要）。`merge` は削除しないので受け付けない |
| `--backup-dir DIR` | 削除・上書きの前に退避するディレクトリ。既定は `~/.dotfiles-backup/<timestamp>/` |

各動詞が受け付ける共通オプションは `_dots_verb_options` で(ドメイン, 動詞)ごとに決まっており、
受け付けないものは動詞ゲートがエラーにする。ドメイン固有のオプション（`brew apply --full`、
`--mcp-only` など）はゲートの対象外で、各実装が検証する。

`make install` や `dots update` のように人が見ていない経路では、`apply` に `--no-prune` を付けて
削除を避ける。例外は、現状の `apply` が完全一致で動くdockとshortcuts。

### npm / pipx

`apply` は宣言にあって未導入のものを入れ、続けて `prune` を実行して宣言と一致させる。
`prune` は宣言にない導入済みパッケージを削除し、削除前に一覧を `<backup-dir>/npm-removed.txt`
（pipxは `pipx-removed.txt`）へ保存する。npm本体は導入済み一覧から除外される。
差分の有無はキャッシュではなく実状態で判定する（`apply` は事前のdiffによる早期終了をしない）。
`sync` が宣言から項目を削除する場合は `--yes` を要求し、なければ何も書き換えずに終了コード2で終わる。
`--dry-run` はキャッシュも書き換えない。

### brew / dock / shortcuts

- **brew**: `prune` は `brew bundle cleanup`（未管理パッケージの削除）と、cleanupの対象外である
  mas アプリの未管理警告を行い、インストールはしない。`apply` は差分だけのインストールに続けて
  cleanupし、`--no-prune` でcleanupを省く。`sync` が `Brewfile` / `Brewfile.local` からエントリを
  削除する場合（システムから削除済みのもの）は `--yes` が必要で、`Brewfile.local` から `Brewfile`
  への昇格に伴う重複除去は削除として扱わない。`--dry-run` はキャッシュも管理ファイルも書き換えない。
  `sync` / `merge` はエントリの追加と削除（と重複除去・並べ替え）だけを行い、既存の行は書き換えない
  （`restart_service:` などの手書きのオプションを保持する）。`brew bundle dump` は1回だけ実行し、`--yes` の確認と
  書き込みで同じ結果と同じ時点の `Brewfile` / `Brewfile.local` を使う（書き込み前に変更されていれば中止する）。同時実行はロックで防ぐ。書き込みは一時ファイルとの入れ替えで行い、その瞬間までに保存された内容があれば、2つのファイルを両方とも元に戻して中止する。戻すまでの間にも保存されたか、ファイルが消されて戻せない場合は、そのファイルだけ戻さず、もう一方の内容を一時ファイル（`*.sync-*`）に残して警告する。書き戻しの間は Ctrl-C と終了シグナル（`SIGTERM` / `SIGHUP`）を受け付けない。`mas` は `diff` / `apply` / `sync` / `merge` のすべてで `id:` により照合し、
  同名でも `id:` が違えば別のアプリとして扱う。記載の `id:` がシステムになく、同名で未記載の `id:` が1つに
  決まる場合は、古い `id:` と新しい `id:` を表示し（`--dry-run` を含む）、`sync` は `--yes` があるときだけ
  置き換え、`merge` は記載の `id:` を残したまま、システムの `id:` を別の行として足す。`id:` のない `mas` 行も1つに決まれば補完する
  （いずれも `Brewfile.local` も同じで、足す先は記載のあるファイルとする）。
  `tap` も他のエントリと同じく、`brew bundle dump` になければ削除対象になる
- **dock**: `sync` は `dockfile` を実機と完全一致させ、他マシン由来の項目（実機に存在しない
  アプリ）も削除する。削除が1件でもあれば `--yes` が必要。`merge` は他マシン由来の項目を保持して
  更新するが、追加のみではなく削除も行う。他マシン由来とみなすのは、実機の現在の状態になく、
  かつこのマシンにパスも存在しない項目だけである。パスがこのマシンに存在するのに現在の状態にない
  項目（このマシンで Dock・サイドバーから外したもの）と、パスが存在する別表記の項目（macOS は
  大文字小文字を区別しないため `wxmaxima.app` と `wxMaxima.app` は別の文字列として扱われ、
  実在する側が現在の状態に置き換わる）は、`merge` でも削除する。削除の有無に `--yes` は要らない。サイドバーの取得ツールが使えないときは、既存のサイドバーの
  項目を空で上書きせず保持する。`apply` は差分のある側を丸ごと再構築するため `prune` は
  N/A で、`apply --dry-run` は `diff` と同じ表示になる。`dockfile` のホーム配下は `~`
  （サイドバーは `file://~/`）で書き、`sync` / `merge` もこの表記で書き出す。絶対パス表記も読める。
  `~` 表記に対応する前のスクリプトは、その項目を他マシン由来とみなし、`apply` で追加しない
- **shortcuts**: `apply` は宣言と完全一致（追加・更新に加えローカルのみの設定を削除）で、
  `--no-prune` は追加・更新のみを行い、`prune` はローカルのみの設定の削除だけを行う
  （残す設定の値は変更しない）。書き込みは差分のあるドメインだけに行う。`sync` が管理ファイルから
  エントリを削除する場合は `--yes` が必要

### Exit code of diff

`dots <domain> diff` は差分があっても終了コード0で、差分の表示だけを行う。`--exit-code` を付けると、
差分があれば終了コード1を返す（想定外の失敗は従来どおり表示のみで、終了コードに影響しない）。
`--summary` は差分の件数を1行で示し、`dots check` の要約と同じ形式である。aiの `diff`
（複数の対象を順に処理する）は `--summary` を受け付けない。

### Migration status

すべてのドメインで、commands.mdの表の「未実装」はなくなった。`--dry-run` は ai 系を除く全ドメイン、
`--yes` は宣言側の項目を削除する `sync` を持つ全ドメイン（brew・dock・shortcuts・npm・pipx・ghq）が
受け付ける（brew は `mas` の `id:` の置き換えにも必要）。ai 系（claude・codex・copilot）の `apply` / `prune` は `--dry-run` を受け付けない。

### ghq / winget

- **ghq**: `apply` は宣言済みを `true` にし、宣言にない `true` を `--unset` する（完全一致）。
  `--no-prune` は `true` にするだけで、宣言にない `true` は一覧表示だけにする。`prune` は
  `--unset` だけを行い、宣言済みのリポジトリを `true` にはしない。`sync` が共通宣言から
  エントリを削除する場合は `--yes` が必要。`--dry-run` は Git config も宣言も書き換えない
  （`keep-up-to-date.sh` と `.ps1` は同じ規則）
- **winget**（Windowsのみ）: `apply` は `WingetPin` の宣言に実際の pin を一致させる（宣言外の pin は
  解除する）。`--no-prune` は pin だけを行い、`prune` は解除だけを行う。判定の前に `WingetPin.cache`
  （gitignore対象のスナップショット）を更新する。`diff` の終了コードは既定で0になった
  （従来は差分ありで1）。差分ありを終了コード1で返すには `--exit-code` を付ける

## dots {claude|codex} diff / apply / prune

MCP・plugin・skill の「宣言（dotfiles 内の設定ファイル）」と「実状態（各ツールの実際の設定）」を比較・同期する。

- `diff`: 差分のみ表示（変更なし）
- `apply`: 宣言済みだが未反映の項目を追加・更新し、続けて `prune` を実行して宣言と完全一致させる。
  `--no-prune` を付けると追加・更新のみを行う（各 `ai/<agent>/*/apply.sh` は追加・更新だけを担当し、
  削除は `prune.sh` が担当する。`dots` がこの2つを順に呼ぶ）
- `prune`: 未宣言かつ dotfiles 管理境界内の項目だけを削除・退避する（管理境界外のユーザー独自設定は対象外）。
  単独でも実行できる
- Codex plugin のうち、`openai-bundled` marketplace のもの（アプリ同梱）と、`plugin/list` で
  remote かつ `INSTALLED_BY_DEFAULT` と判定されるものは Codex 管理のため、宣言との差分・
  `apply`・`prune` の対象外とする

## dots ai diff / apply / prune / update

Claude Code、Codex の順に、各エージェントの同じ操作を一括実行する。
`--mcp-only`、`--plugin-only`、`--skill-only` を指定した場合は、同じ限定オプションを
両エージェントへ渡す。途中のエージェントで `apply` または `prune` が失敗した場合は
そこで終了し、後続エージェントは処理しない。

Copilot は user scope MCP のみを管理し、対応する対象種別とオプションが異なるため含めない。
個別の `dots {claude|codex}` コマンドは引き続き利用できる。

`dots ai update` は `dots ai apply --skill-only --no-prune` の短縮形。ローカルの
`ai/skills/external.json` と隣接するdotfiles-privateの宣言を使い、記録済みの固定版を反映する。
Unixでは、新しい外部スキルの取得が完了した後に既存版を退避する。

Windows でも同じコマンドを `ai/**/*.ps1` で実行する。Unix 版との違いは次のとおり。

- `~/.claude.json` の権限検査（`~permission`）は行わない（Windows に `chmod 600` 相当がないため）
- skill のリンクは `New-Item -ItemType SymbolicLink` で作る。権限がなければ `gsudo` で昇格して
  `apply.ps1` 全体を再実行する（処理は冪等）。`gsudo` がない場合は、開発者モードの有効化を促して失敗する
- 外部 skill の取得は `python3` / `python` を探して `skill-installer` を実行する
- `diff` の終了コードは 1 が差分あり、2 がエラー（想定外の例外）。`dots` は 2 以上を失敗として扱う

## dots commit / dots push

`sync` 系コマンド（`dots brew sync` / `dots npm sync` / `dots pipx sync` /
`dots dock sync` / `dots shortcuts sync` / `dots ghq sync`、および
`dots {brew|npm|pipx|shortcuts|dock|ghq} merge`）は、システムの実態をそのまま管理ファイルへ
書き写すだけで、記述内容に人間の判断を伴わない。この種の変更を都度手動commitする
手間を省くためのコマンド。

**自動commit対象ファイル**（これ以外のファイルは対象外）:

- dotfiles: `macos/Brewfile`, `macos/Brewfile.local`, `npm/npmfile`, `pipx/pipxfile`
- dotfiles-private: `macos/dockfile`, `macos/keyboard-shortcuts.plist`, `ghq/keep-up-to-date`

`dots commit`:
- dotfiles / dotfiles-private それぞれのworking treeを確認する
- 変更ファイルが全て上記の対象ファイルであれば、変更されたファイル名から
  Conventional Commits形式のメッセージ（例: `chore: Brewfile・npmfileを実態に同期`）を
  自動生成してcommitする
- 対象外のファイルが1つでも変更に含まれる場合は、対象ファイルも含めて一切commitせず
  （部分commitはしない）、対象外ファイルの一覧を表示して手動commitを促す
- `Brewfile-pin` やAI（claude/codex/copilot）のMCP・plugin・skill宣言ファイル、
  `ghq/keep-up-to-date.local`（端末固有の手編集専用）は人間が意図して編集する
  （更新対象とするかどうかの判断そのもの）ため対象外。`ghq/keep-up-to-date`は
  `dots ghq sync` / `merge` が実状態から機械的に書くため対象に含める

`dots push [--no-fetch]`:
- 既定では各リポジトリを`git fetch --prune`してから、upstreamに対してunpushedな
  commit群の変更ファイルをまとめて調べる
- 変更ファイルが全て自動commit対象ファイルであれば`git push`する
- 対象外ファイルを含むcommitが1つでも混在する場合はpushせず、該当ファイルと
  リポジトリパスを提示して手動pushを促す
- upstream未設定のリポジトリはスキップする

## git-pull-all / git-sweep / ghq-pull / ghq-update / ghq-sweep / my-hosts

ブランチ同期（pull）とブランチ整理（sweep）、それらを全リポジトリへ広げる`ghq-*`、
複数Macへ広げる`my-hosts`の責務分担と共通ルールを定める。各コマンドのオプションは
スクリプト冒頭のコメントを正本とする（`bin/windows/*.ps1`も同一仕様。`my-hosts`だけは
macOS専用）。

### Responsibilities

| コマンド | 責務 |
|---|---|
| `git-pull-all` | 1リポジトリの全ローカルブランチをupstreamへfast-forward同期する唯一の実装 |
| `git-sweep` | `git-pull-all`のあと、マージ済みブランチを削除する（`--no-pull`で同期を省く） |
| `ghq-pull` | 全リポジトリに`git-pull-all`を実行する（ロックファイルstash付き） |
| `ghq-update` | keep-up-to-dateのリポジトリを`git-pull-all`で更新し、依存更新（uv/npm）と自動PRを行う |
| `ghq-sweep` | 全リポジトリに`git-sweep --all`を実行する |
| `my-hosts` | 上記と`install-my-apps`を宣言した他のMacでssh経由に実行する |

pullの実装を`git-pull-all`だけに置き、`ghq-pull`・`ghq-update`・`git-sweep`はそれを呼ぶ。
ブランチ方針（main/protectedの解決）とworktree判定は`_git-branch-lib.sh`/`.ps1`を共有する。

### git-pull-all

- **fetch**: `fetch --all --prune`（dirty・detached HEADでも実行）。失敗は終了コード1。
  Windows版は、Win32-OpenSSHが`ControlMaster`非対応でfetchのたびに新規SSH接続を張り、
  連続実行するとGitHubに接続を切られる（`kex_exchange_identification: Connection reset`）
  ため、fetchと現在ブランチの`pull --ff-only`は、出力が接続断
  （`kex_exchange_identification`・`Connection reset/closed/timed out`等）を示すときに限り、
  3・10・30秒待って最大3回再試行する。分岐・認証エラー等は再試行しない。
  失敗が確定したときだけgitの出力を表示する
  `upstream`というremoteがあれば、fetchの前に`gh repo sync`でupstreamのデフォルト
  ブランチをoriginへ反映する。`gh`未インストール・未認証（macOSのSSHセッションはキーチェーン
  のトークンを読めず該当する）なら、gitだけでupstreamをfetchしoriginへfast-forward pushする
  （分岐・fetch/push不可は警告のみ）
- **現在のブランチ**: `pull --ff-only`で更新する。dirty・detached HEAD・upstream未設定
  （goneは無表示）の場合は更新せず`warning:`を出す。分岐・コンフリクトで失敗したら
  `error:`を出して終了コード1にする
- **現在のブランチ以外**: 保護ブランチも含め、upstreamへfast-forwardで同期する。
  HEADも作業ツリーも動かさない（`git fetch --no-prune . <upstream>:<branch>`。
  `fetch.prune=true`の設定下でもdstが削除されないよう`--no-prune`を付ける）。
  upstream未設定・goneは対象外、ローカルが先行していれば何もしない、分岐していれば
  `warning:`のみ、他worktreeで使用中のブランチは更新しない（遅れている場合のみ
  `Skipped:`を表示）。dirtyでも作業ツリーは変わらないので実行する
- **保護ブランチの新規作成**: ローカルに無い保護ブランチはoriginから作る。それが`$MAIN`で
  cleanなら切り替える
- **`--fetch-only`**: fetchだけ行い、ローカルブランチは更新しない
- **安全性**: pullはfast-forward-onlyで、暗黙のrebaseやautostashは行わない。
  `Updated ...`は対応するgitコマンドが成功し、ブランチが進んだ場合のみ表示する

### git-sweep

- **同期**: 既定で`git-pull-all`を実行する。失敗しても削除処理は続行し、最後に終了コード1にする。
  `--no-pull`では、upstream同期と`fetch --prune`だけ行う（マージ済み判定に必要）。
  ローカルの`$MAIN`が更新されないため、実際にはマージ済みでも削除されない場合がある
- **dirty worktreeの保護**: 現在のブランチがdirtyなら、checkout・削除を行わずスキップし、
  理由を表示する（`--all`による他ブランチの削除は行う）
- **他worktreeで使用中のブランチの保護**: `git worktree list --porcelain`で明示的に列挙し、
  現在のworktree以外でcheckout中のブランチは切り替え・削除の対象にしない
- **`gone`だけでのマージ済み判定をしない**: リモート追跡ブランチが`gone`でも、
  それだけでは削除しない。squash/rebase merge後のケースは、merge-baseからの差分が
  `$MAIN`側の履歴に実在することを検証してから（git-delete-squashed相当）のみ削除する。
  一致しない場合（未マージ、または追加のローカル専用コミットがある場合）は保持する
- **理由のない`-d`→`-D`フォールバックをしない**: `-D`は、上記の検証でsquash/rebase merge
  として内容一致を確認できた場合にのみ使う
- **成功メッセージは実際の成功時のみ**、**Skipped / Deleted / Remaining の区別**を表示する

### ghq-pull / ghq-update / ghq-sweep

- **対象**: `ghq-pull`と`ghq-sweep`は全リポジトリ（`-s/--status-only`指定時は`ghq-status`で
  異常のあるもののみ。`ghq-status --paths-only --filter`の結果を使うため、dotfilesと
  dev-charterを先に処理する優先順位は適用されない）。`ghq-update`はkeep-up-to-dateの
  リポジトリ（`--pull-all`で全リポジトリのpull、`--all`で`.venv`/`node_modules`のある
  リポジトリまでsync対象を拡張）。`-f/--filter`は3コマンド共通。dotfilesとdev-charterは
  （`-s`未指定時）他より先に処理する
- **ロックファイルstash**: `uv.lock`/`package-lock.json`のみdirtyなら一時的にstashして実行し、
  実行後に復元する（復元でコンフリクトしたら失敗として扱い、stashは残す）。
  それ以外にもdirtyなら、`ghq-pull`は`git-pull-all`がwarning付きで現在ブランチの更新を見送り、
  `ghq-update`は依存更新を`[skip] dirty working tree`で見送り、`ghq-sweep`はリポジトリごと
  `[skip] dirty working tree`で見送る
- **`ghq-update`の依存更新**: pullに成功し、detached HEADでもdirtyでもなくupstreamがある
  リポジトリだけ、`uv sync --upgrade`/`npm update && npm run build --if-present`を実行する。
  `--pull-only`で省き、`--sync-only`（旧`--uv-sync-only`）でpullを省く（同時指定は不可）
- **`ghq-sweep --no-pull`**: `git-sweep`へ渡す

### Output and exit codes (ghq-pull / ghq-update / ghq-sweep)

- スキップは`[skip]`（pullだけの場合は`[skip pull]`）、警告は`[warn]`、競合は`[conflict]`、
  失敗は`[failed]`のタグ行で出す。`git-pull-all`と`git-sweep`は単体コマンドなので、
  警告を`warning:`、失敗を`error:`で出す
- 1つでも`[failed]`のリポジトリがあれば、残りのリポジトリを処理したうえで終了コード1にする。
  スキップと警告は終了コード0
- `ghq-update`では、pull・stash復元・`uv sync`・`npm update/build`の失敗が`[failed]`になる

### install-my-apps

`bin/unix/install-my-apps`は、iCloud Driveの`Build`フォルダのDMGから自作アプリをインストールする（macOS専用）。

- **インストール先**: Swiftのアプリは`/Applications/My Swift`、Tauriのアプリは`/Applications/My Tauri`、
  forkして直したアプリは`/Applications/My Forks`。
  自作アプリが増えても`/Applications`直下を散らかさず、App Store版と同名でも衝突しないため。
- **入れ先を変える**: 環境変数`INSTALL_MY_APPS_SWIFT_DIR`・`INSTALL_MY_APPS_TAURI_DIR`・`INSTALL_MY_APPS_FORKS_DIR`で種類ごとの入れ先を変えられる。
  `/Applications`直下に入れたいときは`/Applications`を指定する（入れ先が旧い置き場そのものなので、旧い置き場の整理は行わない）。
- **種類の決め方**: DMGの置き場で決める。`Build/Swift/*.dmg`、`Build/Tauri/*.dmg`、`Build/Forks/*.dmg`。移行前の`Build`直下のDMGは
  Swift扱いにして、`Build/Swift`へ移すよう知らせる。同じ名前が`Build/Swift`・`Build/Tauri`・`Build/Forks`の
  いずれかにもあるときは、`Build`直下のものを使わない。
- **DMGの名前**: DMGのファイル名（拡張子を除く）をアプリ名とみなす。`<アプリ名>.app`のDMGは`<アプリ名>.dmg`にする
  （例: `Audiveris.dmg`）。違う名前だと、名前指定・再インストール・アンインストールと、
  新旧の両方にあるアプリの保護が効かない。
- **旧い置き場の整理（移行期間の措置）**: `--migrate-old`（既定はON。`--no-migrate-old`か環境変数
  `INSTALL_MY_APPS_MIGRATE_OLD=0`で切る）のとき、`/Applications`直下に残っている同じ自作アプリを、インストール時に
  削除する。削除するのは次のすべてを満たすときだけ: この実行の前から新旧の両方にあったのではない／Mac App Store版でない
  （`_MASReceipt`が無い）／バンドルIDがインストールするアプリと同じ。両方にあったときは、削除せず知らせる（再インストール
  モードでも、実行前の状態で判定する）。全Macの移行が済んだら既定をOFFにする（ロジックは残す）。
- **アンインストール**: 新しい置き場（My Swift・My Tauri・My Forks）のアプリを削除する。旧い置き場に同名のアプリが残っていても、
  App Store版などの別のアプリかもしれないので消さず、知らせる。
- **回帰テスト**: [scripts/test-install-my-apps.sh](../scripts/test-install-my-apps.sh)。Buildフォルダと
  Applicationsを一時ディレクトリに差し替える環境変数`INSTALL_MY_APPS_BUILD_DIR`・`INSTALL_MY_APPS_APPS_ROOT`を使い、
  `--no-gui`で動かす。

### my-hosts

サブコマンドは`status` / `pull` / `sweep`（省略時）/ `update` / `apps`。`apps`以外は対応する
`ghq-*`を実行し、続けて`ghq-status`を実行する（`--no-status`で省く。`status`とは併用不可）。

| サブコマンド | 実行内容 |
|---|---|
| `status` | `ghq-status` |
| `pull` | `ghq-pull` → `ghq-status` |
| `sweep` | `ghq-sweep` → `ghq-status`（`ghq-sweep`が全ローカルブランチのpullも行う） |
| `update` | `ghq-pull` → `ghq-update --sync-only` → `ghq-status` |
| `apps` | `install-my-apps`のみ（`ghq-status`は実行しない。リモートは`--no-gui`付き。`--`以降は`install-my-apps`へ転送。`-f`とは併用不可。Windowsのリモートは`skip`） |

`-f/--filter`は各`ghq-*`の`-f`へそのまま渡す（sshの先のシェルはzsh/bash/pwshのいずれもありうるため、安全な文字だけの値は素のまま、
それ以外は`'...'`で囲んで渡す。`'`を含む値は拒否する）。成功したステップでも`[skip` `[warn` `[conflict` `[failed`のタグ行と
`warning:`で始まる行は表示し、結果表では`ok!`と示す。

回帰テスト:

- [scripts/test-git-pull-all.sh](../scripts/test-git-pull-all.sh): 現在・他ブランチのfast-forward、
  `--fetch-only`、分岐・ローカル先行・dirty・detached HEAD・upstream未設定・gone・他worktree・
  fetch失敗・保護ブランチの新規作成
- [scripts/test-git-fork-sync.sh](../scripts/test-git-fork-sync.sh): upstream同期のgitフォールバック
  （fast-forward、最新時は無動作、分岐時は不変、upstream到達不可はskip、upstream無しは無出力）
- [scripts/test-git-sweep.sh](../scripts/test-git-sweep.sh): マージ済み検出（fast-forward/squash）、
  未マージ保持、dirty・他worktreeの保護、`--no-pull`、`git-pull-all`との統合
- [scripts/test-ghq-pull-update-sweep.sh](../scripts/test-ghq-pull-update-sweep.sh): 失敗の
  分離と終了コード、dirty、ロックファイルstash、`--fetch-only`、`ghq-update`の旧オプション廃止、
  `ghq-sweep --no-pull`（`ghq`コマンドが必要）
- [scripts/test-my-hosts.sh](../scripts/test-my-hosts.sh): 後述の`## my-hosts`節を参照

いずれも使い捨てのリポジトリで検証し、ネットワークアクセスはしない。Windows版（`.ps1`）の
同等テストは、pwsh実行環境で動作確認できるようになってから追加する。

## obsidian-project-home

`obsidian-project-home`は、Git repositoryの`origin`と通常領域のObsidian Project HomeまたはArea Home
`projects/**/*.md`と`areas/**/*.md`のfrontmatter `repositories`を照合する。リポジトリURLはGitHubのHTTPS、SSH、
`github-public:`、`github-private:`形式を`https://github.com/owner/repository`へ正規化する。

- Vaultの既定位置はprivate設定`obsidian/project-home-resolver.conf`の`vault_root`で指定する。環境変数`OBSIDIAN_VAULT_ROOT`または`--vault DIR`は明示的な上書きであり、テストにも使う
- 本文、`External systems`、`private/**`は探索しない。対応付けがない場合はexit `3`、複数ならexit `4`、設定またはfrontmatterが不正ならexit `5`で終了し、既定のモードは推測やProject Home作成を行わない（読み取り専用）
- コマンド名は互換性のため維持する。保守移行後はArea Homeを返し、Archiveは対象外。関連Projectは`area`リンクを使い、`repositories`を重複させない
- `check`は全mappingの重複を検出する。成功時だけexit `0`とする
- `ensure [--description TEXT]`は、既定のモードと同じ解決を行い、対応付けがない場合だけ`projects/repositories/<repository>.md`（名前が衝突すれば`<owner>-<repository>.md`）に雛形を作る。作成してよいのは、GitHub ownerが`auto_create_owners`（private設定`obsidian/project-home-resolver.conf`のカンマ区切り値。環境変数`OBSIDIAN_PROJECT_HOME_AUTO_CREATE_OWNERS`が優先）に含まれるリポジトリだけで、未設定なら既定のモードと同じexit `3`になる。既存ファイルは上書きせず、commitもしない。作成後に再解決し、対象リポジトリが作成したファイルだけに対応付くことを確認する（無関係なリポジトリの重複はVault全体の`check`の対象で、作成を妨げない）。満たさなければ作成したファイルを削除してexit `5`にする。stdoutは常にProject Homeのパス、作成時はstderrに`created: <path>`を出す
- Unix版とPowerShell版は同じ引数・終了コードを提供する。Windowsでは`obsidian-project-home.cmd`がbare command用のshimとなる

Unix版の回帰テストは[scripts/test-obsidian-project-home.sh](../scripts/test-obsidian-project-home.sh)で、GitHub HTTPS/SSH/alias正規化、一意・未登録・重複・不正frontmatter、`ensure`の許可オーナー・冪等性・名前衝突・拒否ケースをネットワークなしで確認する。

## sync-labpc

- ジョブ定義（`~/.config/labpc/jobs.d/<job-name>.conf`）に基づき、SMB共有からこのMacへ
  読み取り専用の一方向rsyncを行う（詳細は[_sync-labpc-lib.sh](../bin/unix/_sync-labpc-lib.sh)冒頭のコメントを参照）
- 既にFinder等でマウント済みの共有があればそれを再利用し、未マウントならこの関数が
  自前でマウントして処理後にアンマウントする（macOSのsmbfsは同一サーバー・共有・
  ユーザーの二重マウントを許可しないため）
- `SMB_USER`にスペース等のURL予約文字が含まれる場合（例: `PPMS-External PC`）は、
  `_labpc_url_encode`が自動的にパーセントエンコードしてから`mount_smbfs`のURLへ
  渡す。非ASCII（日本語等）はUTF-8バイト単位でエンコードする。job conf側では生の
  アカウント名をそのまま書けばよい
- `sync-labpc list`で全ジョブ定義（HOST/SHARE/SMB_USER/REMOTE_SUBPATH/DEST）を
  一覧表示できる

### Password authentication (Keychain)

`SMB_USER`が`guest`以外のジョブは、パスワードを一切スクリプトに持たせていない。
生の`mount_smbfs`（このスクリプトが使う経路）は、ログインキーチェーンの
Internetパスワード項目（server/account/protocol=smbが一致するもの）を自動的に
参照し、TTYの有無に関わらず無言で認証する。これはFinderの「サーバへ接続」
（`open smb://user@host/share`）が保存するのと同じキーチェーン項目であり、
別途スクリプト側でパスワードを管理する仕組みは不要。

初回セットアップ（またはパスワード変更後）は、対象ジョブについて一度だけ

```sh
open "smb://<SMB_USER>@<HOST>/<SHARE>"
```

を実行し、ダイアログで現在の正しいパスワードを入力・「このパスワードを
キーチェーンに保存」を有効にして接続する。以後は`sync-labpc`実行時（Terminal・
LaunchAgentいずれも）、キーチェーンの値がプロンプトなしで使われる。

注意点:

- キーチェーン項目のserverは`HOST`（IP）と一致している必要がある。Finderの接続ダイアログや
  ネットワーク一覧からホスト名（例: `vsm-pc`）で接続して保存すると、項目のserverがホスト名に
  なり、IPで接続する`sync-labpc`からは参照されず毎回パスワードを求められる。
  セットアップは必ず`open "smb://<SMB_USER>@<HOST>/<SHARE>"`（IP指定）で行う
- `sync-labpc`は`mount_smbfs -N`でマウントするため、キーチェーンに使える資格情報が
  ない場合はパスワードを聞かず`マウントに失敗しました`で終了する。複数ジョブでこの
  失敗や`Password:`が続く場合は、Finderの「サーバへ接続」（Cmd+K）で各ジョブを
  IP指定（`smb://<SMB_USER>@<HOST>/<SHARE>`）で接続し直して項目を保存し直すと
  解消した実績がある（日本語・スペースを含むアカウント名でも同様に動作する）
- `open smb://`（Finder経由）は、キーチェーンにパスワードが保存済みでも
  **接続のたびに人間の確認（ダイアログの「接続」クリック）を要求する**。これは
  生の`mount_smbfs`とは別経路（NetAuthAgent）のための仕様で、キーチェーンが
  機能していない証拠ではない。無人実行の可否は生`mount_smbfs`側の挙動だけで
  判断すること
- 上記セットアップ後も`mount_smbfs`が`Authentication error`で失敗する場合は、
  該当ジョブのキーチェーン項目に**古い/間違ったパスワードが残っている**のが
  原因である可能性が高い。ACL（アクセス制御）の変更では直らないため、Finder
  経由で現在の正しいパスワードを入力し直してキーチェーンの値そのものを更新する
- `guest`ジョブはそもそもパスワードが不要なため、この手順は不要

## claude-perms

Claude Code の permissions（`.claude/settings.local.json` / `~/.claude/settings.json`）を
整理するツール。サブコマンドの詳細と正規化規則は [claude-perms](../bin/unix/claude-perms)
冒頭のコメントを参照。

**Windows（PowerShell 版）**: [claude-perms.ps1](../bin/windows/claude-perms.ps1)（bareコマンド名用に
`claude-perms.cmd`シムを併置）は、`bin/unix/claude-perms`（bash + jq）をPowerShellへ移植したもので、
サブコマンド・正規化規則・出力は同じ。違いは次のとおり。

- zshのcdフック連携（`claude-perms shell`）は持たない（zsh専用）
- `pathGlob`は`~`をホームに展開し、`\`を`/`に揃えたうえで、大文字小文字を区別せずに評価する
  （Windowsのパスは大文字小文字を区別しないため）。`*`は`/`を含めて任意の文字列に一致する
- JSON構文エラーの詳細行は.NETのパーサの文言になる（jqの文言とは異なる）
- ホームは`$HOME`。テスト用に環境変数`CLAUDE_PERMS_HOME`で上書きできる
- 出力がリダイレクトされる場合だけ、標準出力をUTF-8に揃える

挙動を変えるときは両方に入れる。`scripts/test-claude-perms-windows.sh`が、同じ入力に対する
unix版との出力・終了コード・書き戻したファイルの一致を検証する（`pwsh`と`jq`が無い環境では何もしない。
Windowsのjqが出力するCRLFはテスト側のシムで除去する）。

- `format` / `check` / `candidates` / `format-global` / `remove` / `remove-global` / `merge` /
  `apply` の8サブコマンドを持つ
- `candidates --json [DIR...]`は、グローバル・pathRuleいずれでも未カバーの移管候補を
  `[{"target": DIR, "allow": [...]}...]`形式のJSONで出力する（人手で必要なものだけへ
  絞り込んでから使う想定）。`remove --json <FILE|->`はそのJSON（絞り込み後でも元の
  ままでもよい）を読み、targetごとの`settings.local.json`からallowに列挙したエントリを
  厳密一致で削除する（既定はdry-run、`--apply`または`-y`で実際に削除）
- `~/.claude/claude-perms.json`（Claude Code本体は読まない専用設定。パス情報を含むため
  実体はdotfiles-privateの`ai/claude/claude-perms.json`）に`pathRules`
  （`pathGlob` → `allow`）を宣言すると、`merge [DIR...]`がDIRの絶対パスに一致する
  pathRuleのallowを`DIR/.claude/settings.local.json`へ**追記**（既存の
  allowはそのまま残す）する。`apply [DIR...]`は同じくpathRuleに一致するDIRを
  対象にするが、そのDIRのallowをpathRuleの内容で**置き換える**（既存のうち
  pathRuleに含まれないものは消える）。`dots brew/npm/pipx/dock/shortcuts`の`sync`
  （システム実態→管理ファイルの方向）とはコマンド名の向きが逆（宣言→ローカル）
  になるため、あえて`sync`ではなく`merge`と名付けている。`pathGlob`は単一文字列の
  ほか文字列配列も指定でき、配列の場合はいずれか1つに一致すればそのpathRuleの
  allowが適用される（同じallowを複数の無関係なパスパターンへまとめて配布したい
  場合に、pathRuleエントリごとallowを重複させずに済む）。複数のpathRuleが
  一致した場合、および1つのpathRule内でpathGlobの複数要素が一致した場合も、
  allowを全て合成する（OR/和集合）。一致するpathRuleが無いDIRはmerge・applyとも
  何もしない（settings.local.jsonを空にするような操作はしない）。pathRuleを
  外しても、過去に`merge`で追加したエントリを自動削除はしない（`apply`なら
  次回実行時に置き換えで消える）。典型的な移管フロー: `candidates`（`--json`も可）
  でローカル限定のallowを確認する→必要なものだけ`claude-perms.json`の
  `pathRules`へ手動で追記する→`apply`を実行すると、そのDIRのallowはpathRuleの
  内容だけになり、昇格しなかった残りは自動的に消える（merge・apply同様、
  dry-run無しで直接書き込む）。pathRuleを作らず個別に削除したいだけの場合は
  `remove --json`を使う
- `format` / `format-global` / `merge` / `apply`は、残ったBash allowエントリのうち末尾wildcard
  （`cmd:*`等）を持つものについて、run-quiet修飾版（`run-quiet cmd:*`）がまだ無ければ
  自動追加する（「素のコマンドを許可していればrun-quiet版も許可されているとみなす」
  という方針のため、pathRules・グローバル側は素のコマンドだけ書けばよい）。ただし
  これは「無ければ足す」自動補完に限られ、`format`の実削除判定（グローバルで
  カバー済みのローカルエントリを消す判定）はrun-quiet版を誤って失わないよう厳密な
  前方一致のままにしている。`candidates`の「pathRuleでカバー済みなので除外」判定
  だけは、run-quiet修飾版も考慮する緩い判定を使う
- `~/.claude/claude-perms.json`の`forbiddenAllow`に列挙したエントリ（例:
  `Bash(run-quiet:*)`のような無制限wildcard）は、`format`/`format-global`が
  ローカル・グローバルどちらのallowからも自動削除する

## dots ghq

`ghq-update`の更新対象は各リポジトリの`git config local.keep-up-to-date`（`true`のみが
対象。未設定はグローバル既定の`false`）で決まる。リポジトリごとにGit configを手で
設定するとどれが対象か分からなくなるため、対象リポジトリの一覧を
dotfiles-privateの宣言ファイルとして管理し、`dots ghq`で実状態と突き合わせる。
リポジトリ名（privateリポジトリを含む）を公開リポジトリへ書かないため、
宣言ファイルはdotfiles-privateに置き、ロジックだけをdotfiles（`ghq/keep-up-to-date.sh` /
`.ps1`）に置く。

**宣言ファイル**（dotfiles-private配下）:

- `ghq/keep-up-to-date`: 共通の宣言。1行1件でghq rootからの相対パス
  （`github.com/<owner>/<repo>`）を書く。`#`以降はコメント
- `ghq/keep-up-to-date.local`: この端末だけの追加分（`.gitignore`対象、手編集専用）。
  `Brewfile.local`と同様に追加のみで、打ち消し（`!`等）やglobは持たない
- 宣言の集合は両ファイルの和集合。比較は大文字小文字と末尾スラッシュを区別しない
- 雛形は`templates/dotfiles-private/ghq/keep-up-to-date.example`

**実状態**は各リポジトリの`git config --local --get local.keep-up-to-date`が`true`かどうか
（グローバル設定の影響を受けない）。`false`は書かず、対象から外すときは`--unset`する。

**コマンド**（`dots ghq {apply|diff|sync|merge}`。`cache`は実状態をGit configから直接読めるため持たない）:

| 動詞 | 動作 |
|---|---|
| `diff` | 宣言と実状態の差分を表示（差分があれば終了コード1）。`+actual`は`true`だが宣言なし、`-file`は宣言済みだが`true`でない |
| `apply` | 宣言 → 実状態。宣言済みの取得済みリポジトリを`true`にし、宣言にない`true`は`--unset`する（完全一致）。明示的な`false`は触らない |
| `sync` | 実状態 → 共通宣言（完全一致）。宣言にない`true`を追加し、`true`でない取得済みエントリを削除する |
| `merge` | 実状態 → 共通宣言。追加のみで削除しない |

- `sync` / `merge`の書き込み先は共通宣言のみ。`.local`は書き換えず、`.local`で宣言済みの
  リポジトリは共通宣言へ昇格させない。書き戻しではコメント・空行を先頭にまとめ、
  エントリは重複を除いて大文字小文字を無視してソートする
- ghq rootに取得されていないリポジトリは、宣言にあっても全動詞で無視する（`diff`で
  警告せず、`sync`でも削除しない）。取得された時点で次の`apply`から有効になる
- `.local`にだけ宣言され`true`でないリポジトリは、`sync`では共通宣言に関係ないため
  `diff`に残り続ける（`apply`で解消する）
- 宣言ファイル（共通）が無い、または`ghq`が無い場合、`dots check`のサマリは何も表示せず、
  `dots ghq`各動詞はエラーで終了する。スクリプトの終了コードは、`diff`の差分ありが1、
  エラー（宣言なし・`ghq`なし・引数誤り・想定外の失敗）が2で区別し、`dots ghq diff`は
  他の`diff`と同様に差分ありを正常終了として扱い、エラー（2）だけを伝える
- 複数の`ghq`rootが設定されている場合も、各リポジトリを所属するrootからの相対パスとして扱う
- `dots check`は差分があるとき`⚠ ghq keep-up-to-date: +N 宣言なし / -N 未適用`を表示する。
  Windowsの`dots check`は`ghq diff --summary`の結果を要約の1行（`⚠ ghq keep-up-to-date: ...`）として表示する
- 未決定（`.venv`/`node_modules`はあるが宣言も`true`もない）リポジトリの検出は行わない。
  全体の状態は`ghq-status`のKEEP列で確認する

テスト用に`GHQ_ROOT`（ghq root）と`DOTFILES_PRIVATE_DIR`（dotfiles-privateの場所）で
上書きできる。回帰テストは[scripts/test-ghq-keep-up-to-date.sh](../scripts/test-ghq-keep-up-to-date.sh)
（Unix版のみ）。

### dots ghq get

`keep-up-to-date`は「取得済みのうち更新するもの」の宣言で、取得そのものは宣言しない。
skillが使うPythonスクリプトやChrome拡張、`obsidian-vault`を作業PCで常に取得済みにするため、
取得の宣言を別に持つ。

- **端末の役割**: `host/role`（`.gitignore`対象）に`work`か`other`と1語で書く。`work`の端末だけが
  下記の取得とpipxの`ghq:`指定のeditable導入を行う。ファイルがなければ`other`（サーバーや、
  まだ作業PCにしないWindowsなど）。環境変数`DOTS_HOST_ROLE`が`host/role`より優先する。
  `dots check`は、macOSで未設定・不正なときだけ`⚠ host/role`を表示する。判定は
  [scripts/host-role.sh](../scripts/host-role.sh)
- **宣言**（dotfiles-private）: `ghq/get`（共通）と`ghq/get.local`（この端末だけ、`.gitignore`対象）。
  書式は`keep-up-to-date`と同じ（ghq rootからの相対パスを1行1件）。雛形は
  `templates/dotfiles-private/ghq/get.example`
- **`dots ghq get [--dry-run] [--force]`**: 宣言のうち未取得のものだけ`ghq get`する。取得済みは
  更新しない（更新は`ghq-pull`/`ghq-update`）。役割が`work`でなければ何もせず正常終了する
  （`--force`で役割を無視）。取得に失敗した（privateリポジトリで`gh`未認証など）場合は
  失敗を表示して続行し、最後に終了コード1を返す。動詞表（apply/diff/…）の外の独立アクションで、
  `dots update`（macOS）が`ghq-update`の前に呼ぶ
- `dots check`は`work`の端末で未取得の宣言があると`⚠ ghq get: -N 未取得`を表示する
- **pipx連携**: `pipx/pipxfile`のインストール元を`ghq:<ghq rootからの相対パス>`にすると、
  `work`の端末では`dots pipx apply`が取得済みのcheckoutから`pipx install --editable`で入れる
  （未取得なら`ghq get`。`git+https`で導入済みのものは`--force --editable`で入れ直す）。
  `work`でない端末やghqがない端末では`git+https://<相対パス>`から通常どおり入れる。
  editableのパッケージの更新は`ghq-pull`が担い、`pipx upgrade-all`は不要
- Windowsは未対応（`ghq/get.ps1`と`host-role.ps1`を足せば`work`にできる）

回帰テストは[scripts/test-ghq-get.sh](../scripts/test-ghq-get.sh)。

## my-hosts

`bin/unix/my-hosts`は、宣言した他のホストで`ghq-pull`/`ghq-update`/`ghq-sweep`/`ghq-status`/`install-my-apps`を
ssh経由で実行する。実行元はmacOS専用（`scripts/check-bin-parity.sh`の例外）で、対象にはmacOSに加えて
Windowsも宣言できる。サブコマンドと
共通ルールは前節、詳細なオプションは[my-hosts](../bin/unix/my-hosts)冒頭のコメントを参照。

- **対象の宣言**: dotfiles-privateの`hosts/hosts`に、実行元ごとに1行1件で書く
  （`<実行元>: <sshホスト名> ...`）。実行元は`scutil --get LocalHostName`と大文字小文字を
  区別せず照合し、一致しなければ`--from NAME`で指定する。どちらでも決まらない、または
  宣言にない実行元はエラーとする。対象は実行元ごとに非対称でよい（全ホスト相互とは限らない）。
  端末固有の追加分は`hosts/hosts.local`（`.gitignore`対象、手編集専用）に書く
- **処理順**: ホスト間は並列に処理する（`-j N`で同時数を制限、`-j 1`で逐次）。表示と結果表は
  実行元自身（`--no-local`で省略）→宣言順のリモートの順にまとめて出す。ステップはサブコマンドで決まり（`status` / `pull` /
  `sweep`（既定）/ `update`）、ホスト内では逐次に実行する。`--no-status`でstatusを省く
  `-H`は宣言済みの対象だけを絞り込む（宣言にないホストはエラー）
- **リモート実行**: `ssh -o BatchMode=yes -o ConnectTimeout=5 <host> ghq-pull`のように、
  リモートの`ghq-*`を直接呼ぶ（`my-hosts`は再帰しない）。非対話sshでも`~/.local/bin/dotfiles`が
  PATHに入っていることを前提とする
- **Windowsを対象にする場合の制限**: OpenSSHサーバーを有効にし、鍵認証（管理者ユーザーなら
  `administrators_authorized_keys`）とDefaultShellのpwsh（`HKLM:\SOFTWARE\OpenSSH`の`DefaultShell`）を
  設定すると、`status`は実行できる（`status`はネットワークを使わないため動く見込みだが未確認）。pwshのprofileが`~/.local/bin/dotfiles`をPATHに入れ、
  ssh経由の非対話実行では出力をUTF-8にそろえ、起動時の警告表示を出さず、gitのsshが入力待ちで
  止まらないようにする。**`pull`/`sweep`/`update`はGitHubへのfetchが必要で、現時点では未対応**。
  `apps`は`install-my-apps`がmacOS専用（Windows側はスタブ）のため、呼ばずに最初から`skip`する。
  宣言で`<ホスト>:windows`と書いたホストでは、これらのステップをsshで実行せず`[skip]`（結果表は`skip`、
  終了コードに影響しない）として通知する。実装（`step_command`）は残してあり、`WINDOWS_SKIP_STEPS`を空にすれば有効化できる。
  sshd経由のセッションはネットワーク型ログオンになり、ssh-agentに預けたパスフレーズ付きの鍵で
  GitHubへ署名できず、`Permission denied (publickey)`で失敗する（`ssh-add -l`で鍵は見える。
  原因はこの観測からの推定で、Windows側の設定では解消できなかった）。解消するには、agentを使わない
  非対話用の鍵（パスフレーズ無し）などが必要で、対応時期は未定（Windows側の更新待ち）
- **sshの警告抑止**: リモート接続には`-o WarnWeakCrypto=no`を付け、サーバーがポスト量子鍵交換に
  未対応であることの警告（OpenSSH 10.1以降のクライアントが出す）を表示しない。Windows同梱の
  OpenSSH（9.5p2）は未対応で、`winget`の`Microsoft.OpenSSH.Preview`（10.0）なら対応する見込みだが、
  sshdを置き換えるため未検証。正式リリースを待って更新する
- **失敗の扱い**: 接続不能・認証失敗（鍵ファイルが無い場合を含む）・コマンド失敗はすべて失敗とし、
  残りのホストは続行する。接続できなかったホストの残りのステップは`skip`と表示する。
  終了コードは失敗が1つでもあれば1
- **出力**: 既定は失敗したステップと`status`の出力だけを表示し、`-v`で成功したステップの出力も表示する。
  全出力は`~/.cache/dots/hosts/<host>.log`に残す。最後にホスト×ステップの結果表を出す。
  `status`は既定で異常のあるリポジトリだけ、`-a`で全件
- **スキップ・警告**: `ghq-pull`/`ghq-sweep`等はdirtyによるスキップなどを`[skip ...]`/`[warn]`/
  `[conflict]`/`[failed]`のタグ行で、`git-pull-all`/`git-sweep`は`warning:`行で出し、終了コードは
  0のままにする。成功したステップでも、これらの行を直前のリポジトリ見出し付きで必ず表示し、
  結果表では`ok!`と示す（終了コードには影響しない）
- **進捗表示**: 標準エラー出力が端末のときは、ホストごとに1行（`pull:ok sweep:⠹ status:-` の形）で
  ステップの状態を更新表示する。完了後に消してから宣言順の出力と結果表を出す。
  端末でない場合や`--no-progress`では出さない
- **`apps`**: ログインしているとは限らないリモートでは`install-my-apps --no-gui`を実行する
  （アプリの終了・ウィジェットキャッシュのクリア・起動・ウィジェット編集画面を省く。ウィジェット拡張は
  そのMacで次にアプリを起動したときに登録される）。実行元自身は通常どおりGUI付き。
  `--`以降の引数は各ホストの`install-my-apps`へ上記と同じ規則でクォートして転送する。
  `bin/windows/install-my-apps.ps1`はスタブで、何もせず専用の終了コード64で終了する。`my-hosts`は
  `apps`で64が返ると失敗ではなく`skip`（`[skip] apps: このホストでは未対応です`）として扱い、
  終了コードにも影響させない
- **Raspberry Pi（`<host>:rpi`）**: `status`/`pull`/`sweep`/`update`はMacと同様にsshで実行し、
  macOS専用の`apps`だけ`skip`にする（`install-my-apps`を呼ばない）。実機のssh動作は手動で確認する
- **`--dry-run`**: 実行内容だけを表示し、sshもコマンドも実行しない

回帰テストは[scripts/test-my-hosts.sh](../scripts/test-my-hosts.sh)（sshと`ghq-*`は偽のコマンドに
差し替える）。Windows版の`my-hosts`（Windowsを実行元にする）は作らない。
Windowsを対象にした実機のssh動作は自動テストの対象外で、手動で確認する（`apps`のskipは確認済み、`pull`系は上記の制限により`:windows`宣言でskipする）。

## ghq-status

`bin/unix/ghq-status` の BRANCHES 列・DEV-CHARTER 列・keep-up-to-date 判定ロジックは [ghq-status](../bin/unix/ghq-status) 冒頭のコメントと [DEVELOPING.md](../DEVELOPING.md) を参照。

BRANCHES列は`.gitattributes`の`repo-protected-branches`をローカル・origin双方、
`repo-remote-only-branches`をoriginだけの期待ブランチとして検証する。総数だけでなく
ブランチ名と配置も比較し、欠落・余分・remote-onlyのローカル作成をハイライトする。
Unix版とWindows版は同じ判定規則を使う。

配色は、対応が必要な状態を赤（保護対象外のBRANCH、cleanでないGIT STATUS、
BRANCHESの方針違反、古いDEV-CHARTER）で示す。KEEPは更新対象の`keep`を緑、
更新対象外の`skip`をグレーで示し、`local.keep-up-to-date`が未設定の場合も
実際の更新動作に合わせて`skip`と表示する。

各リポジトリの状態取得では、status・branch・upstream差分・stashを
`git status --porcelain=v2 --branch --show-stash --ahead-behind --untracked-files=all`で
一括取得する（この取得は`_status_summary`として独立しており、本体・追加worktree行の
両方から呼ぶ。内部で使うローカル変数名に`path`を使わないこと — zshでは`path`が
`$PATH`と連動する特殊パラメータで、`local path=...`が`$PATH`自体を壊し、以降の
git呼び出しがすべて失敗する）。属性、fallback設定、
ref一覧もそれぞれ1回のGit呼び出しで取得し、リポジトリ単位では並列に処理する。
並列数は環境変数`GHQ_STATUS_JOBS`で変更でき、未設定時は8とする。収集完了後に
元のリポジトリ順へ並べ直すため、並列数によって表示順は変わらない。

### Linked worktrees

`ghq list -p`の各リポジトリで`git worktree list --porcelain`も見て、本体以外の
worktree（`git worktree add`で別ブランチを別ディレクトリにcheckoutしたもの）があれば、
本体の行の直後に追加行として表示する（存在しなければ何も増えない）。

- **ghqが列挙するlinked worktree**: `ghq list -p`は`.git`がファイルのworktreeも
  リポジトリとして列挙する。`git rev-parse --git-dir`が`--git-common-dir`と異なる
  （linked worktree）ものは独立行にせず、親リポジトリの`↳`行としてだけ1回表示する
  （親のworktree listにある本体は`-ef`で除外するため、worktree側から親が子として出ることもない）
- **追加行のREPO列**: `↳ <worktreeディレクトリのbasename>`。グループ（表の見出し）は
  本体と同じ（`ghq list -p`上のパスのディレクトリ階層で決まる。worktree自体は
  ghqルート外にあることが多い）
- **BRANCH・GIT STATUS**: その worktree 自身の値（本体とは独立。`_status_summary`を
  worktreeのパスに対して個別に呼ぶ）
- **BRANCHES・DEV-CHARTER・KEEP・policy_ok**: リポジトリ全体（`.git`を共有）で
  共通の値を再利用する（worktreeごとに変わらない。DEV-CHARTERはworktree側の
  チェックアウト内容を見ていないため、本体のVERSIONをそのまま使う）
- **quiet row判定**: 本体行と同じ`_is_quiet_row`を使うため、保護ブランチでclean、かつ
  リポジトリ全体がpolicy_ok・BRANCHES一致・DEV-CHARTER最新であれば、追加行も
  `-a`無指定時は非表示になる。ただしpolicy_ok・BRANCHESはリポジトリ全体の値なので、
  worktreeで未知のローカルブランチをcheckoutしている時点でリポジトリ全体がpolicy違反
  となり、本体行も含めて表示される（想定どおり: アクティブなworktreeがあれば注目対象）
  追加行が1行でも表示される場合は、本体行がquietでも、どのリポジトリのworktreeか分かるよう
  本体行も表示する
- **`-p/--paths-only`**: worktreeのパスも対象外のリポジトリと同様の基準で出力される
  （`ghq-pull -s`/`ghq-sweep -s`がそのまま使えば、dirtyなworktreeも処理対象になる）

`-f/--filter`が1件もマッチしない場合、`repo_list`は空配列になる（zshの
`${(f)$(...)}`は空文字列の展開結果を1件の空文字列を持つ配列にしてしまうため、
展開前に空文字列判定をしている。この対処が無いと`_collect_repo`が空パスで呼ばれ、
`git -C ""`が「カレントディレクトリのまま」解釈されて無関係なリポジトリ（ghq-status
を実行したディレクトリ）を表示してしまう）。

## ghq-build-deploy

`bin/unix/ghq-build-deploy`は、swift系・chrome系・tauri系のように複数リポジトリへ分かれた
自作アプリの`make build`/`make deploy`/`make ios`を1コマンドでまとめて回すためのもの
（macOS専用。`xcodebuild`を伴うswift-\*のビルドがmacOS前提のため、chrome-\*/tauri-\*も
同じMacでの一括実行に合わせている。`scripts/check-bin-parity.sh`のEXCEPTIONSに記載）。

- **対象リポジトリの判定**: `ghq list -p`のbasenameが次のグロブに大小文字区別なく一致する
  ものを対象にする。名前に`template`を含むリポジトリ（closed-template等の雛形）は対象外。
  - `swift-*` → 候補ターゲット: `deploy ios`
  - `chrome-*` → 候補ターゲット: `build`
  - `tauri-*` → 候補ターゲット: `deploy`
- **候補ターゲットの絞り込み**: 候補のうち、そのリポジトリのMakefileに実在するもの
  （`make -n <target>`が成功するもの）だけを、記載順にすべて実行する。候補が1つも
  存在しない・Makefileが無いリポジトリはスキップする（例: swift-\*でも`ios`ターゲットが
  無いmacOS専用アプリは`deploy`だけ実行する）。
- **個別リポジトリの上書き**: [bin/ghq-build-deploy-targets](../bin/ghq-build-deploy-targets)に
  `<パターン> <ターゲット...>`を1行書くと、そのリポジトリでは既定のグループ判定・template
  除外より優先してその候補を使う。`bin/ghq-upstream-pr-allow`と同じ書式（`#`コメント、
  globパターン）
- **`-f/--filter`**: 上記の判定より前に、リポジトリパスを正規表現でさらに絞り込む
  （`ghq-status`等と同じ位置づけ）
- **`-n/--dry-run`**: 実際には`make`を実行せず、実行対象（リポジトリ・ターゲットの組）だけ表示する
- **実行**: 1リポジトリ・1ターゲットずつ逐次実行し、出力はバッファリングせずそのまま流す
  （並列化しない。ビルドログを順番に確認できることを優先する）
- **失敗の扱い**: 失敗した`make`実行があっても処理は継続し、最後に失敗の一覧を表示して
  終了コード1で終了する。対象ターゲットが1つも無いリポジトリへのスキップは終了コード0

回帰テスト: [scripts/test-ghq-build-deploy.sh](../scripts/test-ghq-build-deploy.sh)。使い捨ての
ghqルートとリポジトリ（Makefile付き）を用意し、グループ判定・template除外・個別上書き・
複数候補ターゲットの絞り込み・`--dry-run`・失敗時の終了コードを検証する。ネットワーク
アクセスはしない。

## measure-doc-size

`scripts/measure-doc-size.py`は、常時読込文書（`~/.ai/AI_CONTEXT*.md`と、`ghq list -p`で列挙した
各リポジトリ直下の`AI_CONTEXT.md`）の行数・最大表示幅・概算トークン数を表で出す。月1回の手動実行を想定し、
`pre-commit`や`dots`には組み込まない。[doc-lint](#doc-lint)の測定・対象範囲・frontmatter判定の共通ロジックでもある。

- 目安は行数200、表示幅200桁、トークン数3,000（`--kind reference`では6,000）。超過した値に`*`を付けるだけで、
  終了コードは常に0（強制しない）。分割の判断はこの出力を見て人が行う
- 行数・トークン数はfrontmatterを除いた本文で数える
- 表示幅は、行を文末（`。！？!?`と、後ろに空白が続く`.`）で切った断片の最大幅。全角（East Asian WidthがW/F）を
  2桁と数え、コードブロック内・表の行・URLを含む行は対象外。長い1行でも文が短ければ超過にならない
- トークン数はClaudeの正確なトークナイザがないため、`ASCII文字数 / 4 + 非ASCII文字数`の概算（表では`~`付き）
- `--path <file>...`で任意のファイルを測る。`--json`で機械可読な出力にする
- `--inventory`は、全リポジトリ（`ghq list -p`。`--root DIR...`で差し替え可）の追跡済み`.md`を、各リポジトリの
  [`.doc-lint.toml`](#doc-lint)の対象範囲で走査し、リポジトリ別の集計表と、サイズ超過・frontmatter不備のファイル一覧を出す。
  `--json`は全ファイルの値を出す。`obsidian-vault`の`private/**`は既定で対象外。`--include-private-counts`を付けると
  ファイルのパスや内容を出さず件数だけを集計する（`private/records/**`は常に対象外）
- 回帰テストは[scripts/test-measure-doc-size.sh](../scripts/test-measure-doc-size.sh)（一時ファイルのみ使う）

## doc-lint

`scripts/doc-lint.py`が、commitでステージされたMarkdownのサイズとfrontmatterを検査する。グローバルフックから呼ぶ。

- `git/hooks/pre-commit`（`pre-commit run`の成功後）: 警告の表示と偏差ログの記録だけで、commitは止めない
- `git/hooks/commit-msg`: `pre-commit run`の成功後に`doc-lint.py --commit-msg <msgファイル>`を呼ぶ。
  ブロックが有効で、ブロック対象があり、`Doc-Lint-Override`が無いときだけ終了コード10を返し、フックはcommitを止める
  （pre-commitのステージではcommitメッセージが見えず、`-m`の`Doc-Lint-Override`を判定できないため、止めるのはここ）

ブロックの開始日が未設定のあいだは、従来どおり警告のみで終了コードは常に0。内部エラー（Python例外）も握りつぶして
commitを止めない（意図したブロックだけが終了コード10になる）。`hooks.skip-policy-check=true`のリポジトリではフック自体が
先に終了するため検査しない（他人管理のリポジトリ向け）。ただし黙っては外せず、`commit-msg`が`doc-lint.py --log-skip`で
スキップしたcommitを[偏差ログ](#deviation-log-and-doc-lint-override)に残す。Python 3.11以上（`python3`または`python`）が無い環境では静かにスキップする。
Python標準ライブラリのみ。

手動実行用に`doc-lint`コマンド（`bin/unix/doc-lint`・`bin/windows/doc-lint.ps1`）がある。`scripts/doc-lint.py --all`を呼び、
カレントのリポジトリの作業ツリー（追跡・未追跡、`.gitignore`除く）のMarkdownを検査対象範囲に従って全件、標準出力へ出す。
ログは書かず、10件の省略もせず、commitを止めない。末尾にブロックの状態、猶予（`[[grace]]`）の残数、対象のない猶予の
エントリ、除外（`[[exclude]]`）の一覧・理由・件数、そのリポジトリで`hooks.skip-policy-check`が有効かどうか
（有効なら偏差ログのスキップ件数つき）を毎回出す。フックと違い内部エラーは握りつぶさず表示し、`.doc-lint.toml`に
エラー（廃止したキー・理由のないエントリなど）があれば終了コード1で終わる。

- 検査対象はステージ済み（index内容）のファイルだけ。編集していないファイルは判定しない。HEADとの比較もしない
  （ブロックはファイルの現在の大きさだけで決める）
- 警告は標準エラー出力に先頭10件まで出す（例: `doc-lint (warn only): 3 file(s)`、ブロック有効時は
  `doc-lint: 3 file(s), 1 blocking (...)`）。ブロック対象の行を先頭に並べ、`[BLOCK]`を付ける。pre-commitフレームワーク経由では
  成功時の出力が隠れるため、フックのスクリプトから直接出す。`private/`配下のパスは`private/<redacted>`と表示・記録する
- 1ファイル2MiB超は内容を解析せず`size-bytes`の警告だけにする（遅くならないため。ブロックはしない）
- マージコミット（`MERGE_HEAD`あり）の途中ではブロックしない（他人の変更を取り込むだけのため）

### Scope and .doc-lint.toml

既定は、リポジトリ内のすべての`*.md`（`.git`・`.obsidian`と`docs/dev-charter/**`は除く）。リポジトリ直下に
`.doc-lint.toml`があればそれを優先する。すべて省略可能で、読めない・型が違う場合は既定にする。

~~~toml
scope = "default"   # "default"（上記）または "all"（docs/dev-charter/** も含める）。広げるだけで、狭める手段ではない

[[exclude]]              # すべての検査から外す（複数書ける）。自分の文書ではないものだけ
path = "vendor/**"       # glob（他の項目と同じ書式）。必須
reason = "取り込んだ他人の文書"  # 必須。空・欠落ならそのエントリは無視して（検査して）エラーを出す

[[grace]]                # サイズの猶予（複数書ける）
path = "docs/big.md"     # glob
max_lines = 450          # 行数の上限。max_tokensと少なくとも一方が必要（どちらも正の整数）
max_tokens = 9000
reason = "長い一次資料の転記"   # 必須。空なら、そのエントリは無視して理由を警告する
~~~

globはgitignore風で、パスはリポジトリ基準。`**`はディレクトリをまたぎ、`*`と`?`は`/`にマッチしない。
`/`を含まないパターンはファイル名だけに対して全階層でマッチする（例: `CHANGELOG*.md`）。

警告なしで検査を外す設定は置かない。`exempt_all`・`exempt_size`・`exempt_frontmatter`は廃止し、書いてあると**エラー**
（手動`doc-lint`は終了コード1、警告にも毎回表示）で、**設定自体は効かない**（その文書は検査される）。未知のキー・不正な
`scope`・読めない`.doc-lint.toml`もエラーで、読めないときは設定全体を無視して標準の上限で検査する。

### Exclude

`[[exclude]]`は、vendor・subtree・生成物・原文照合のあるファイル、設定として読み込まれるためfrontmatterを付けられない
ファイルなど、自分の文書として検査できないものだけをサイズ・frontmatterの両方から外す。自分の文書を大きいから、
frontmatterが面倒だからという理由で外さない（サイズは`[[grace]]`、frontmatterは付ける）。

- `path`と`reason`は必須。どちらかが空・欠落のエントリは無視する（そのファイルは検査される）
- 手動`doc-lint`は毎回、エントリごとのglob・理由・除外したファイル数と合計を出す。どのファイルにも一致しない
  エントリは「matches no Markdown file in scope」と報告する（組み込みの対象外と重なるものも同様）。除外したファイル名は
  出さない（`private/`配下の名前を出さないため）
- `scope`は`default`が組み込みの最小の対象で、`all`は`docs/dev-charter/**`を足すだけ。どちらも検査対象を、
  この組み込みより狭めない（狭められるのは`[[exclude]]`だけで、理由と報告がつく）

### Checks

- サイズ: 本文（frontmatter除く）が200行を超える、または概算トークンが上限を超えると警告する。変更履歴（`CHANGELOG*.md`と`*-changelog.md`）は追記するだけの記録なので、サイズ（行数・トークン・幅）は検査しない（組み込みの除外）。上限は
  `AI_CONTEXT*.md`・`CLAUDE.md`・`AGENTS.md`・`SKILL.md`が3,000（常時読込）、それ以外が6,000（参照文書）
- 表示幅: 警告ではなく参考表示（`(info)`）。定義は[measure-doc-size](#measure-doc-size)と同じ（文ごとの最大幅が200桁超）
- frontmatter: YAML frontmatterがあり、`description`が空でない1行であること（`|`・`>`・複数行・閉じていない引用符は不可）。
  警告の値は`no-frontmatter`・`no-description`・`empty-description`・`multiline-description`。
  このうち、`description`が無い`no-frontmatter`・`no-description`・`empty-description`はブロック対象。
  `multiline-description`は警告のみ。
  組み込みの除外（ファイル名で判定。設定では増やせない。付けられないものは`[[exclude]]`）: `README*`、`CHANGELOG.md`、
  `CONTRIBUTING.md`、`SECURITY.md`、`CODE_OF_CONDUCT.md`、`DEVELOPING.md`、`LICENSE*`、`AGENTS.md`、`CLAUDE.md`
  （ツールが設定としてそのまま読み込む）、`.github/**`。`read_when`は任意で、無くても警告しない
  （`docs/**`とAI向け文書では書くことを推奨する）

### Blocking schedule

ブロックの基準は、サイズ比`r = max(行数 / 200, 概算トークン / 上限)`（上限は上記の3,000または6,000）が、日程表のラインを
超えるかどうかだけで決める。ラインは開始日からの経過日数`t`で、`blockline(t) = 1 + 2 × exp(-t / 28)`（`t >= 90`で1.0）。
開始日（`t = 0`）は3.0倍で、`t = 28`で約1.74倍、`t = 56`で約1.27倍、`t = 89`で約1.08倍、`t >= 90`で1.0倍
（目標どおりの上限）になる。定数（3.0・28・90）は`scripts/doc-lint.py`の先頭の`BLOCK_START_RATIO`・`BLOCK_TAU_DAYS`・
`BLOCK_PERIOD_DAYS`の1か所にまとめる。

- 開始日はグローバル設定: 環境変数`DOC_LINT_BLOCK_START`（`YYYY-MM-DD`）、なければ設定ファイルの`block_start`
  （TOMLの日付または`"YYYY-MM-DD"`の文字列）。設定ファイルは、環境変数`DOC_LINT_CONFIG`（指定時はこれだけを使う）、
  なければこのマシン専用の`~/.config/doc-lint/config.toml`（あれば優先）、なければdotfilesに置いた共有の既定値
  `git/doc-lint.toml`の順に選ぶ。共有の既定値はdotfilesをpullすれば全マシンに届く。
  **どこにも無ければブロックしない（警告のみ）**。不正な値も無効（警告に理由を出す）。
  開始日より前の日付はまだブロックしない。リポジトリごとの`.doc-lint.toml`には置かない（グローバルフックの設定のため）
- 警告は2段階: ラインの75%以上は「あと少しでブロック」（`near block`）、標準の上限（1.0倍）を超えると「目標超過」
  （従来の`lines N>200`などの警告）。どちらもcommitは止めない
- frontmatterの`description`が無いファイルは、開始日以降ブロックする（日程表のラインとは無関係）
- テスト用に、環境変数`DOC_LINT_NOW`（`YYYY-MM-DD`）で今日の日付を差し替えられる

### Grace

`.doc-lint.toml`の`[[grace]]`は、長くて当然のファイルへの期限付きではない猶予で、`path`・`reason`・上限
（`max_lines`か`max_tokens`、またはその両方）を持つ。

- 猶予のあるファイルは、日程表ではなく、**そのエントリの上限**で判定する。上限は絶対で、日程表に関係なく超えるとブロックする
  （ブロックが有効なとき）。上限以内ならブロックしないが、**毎回警告する**（`grace: lines 700/800, tokens ... (reason: ...)`）
- 上限が標準の上限（200行・3,000/6,000トークン）に収まっているファイルには、エントリの削除を促す警告を出す
- 手動`doc-lint`は、猶予のあるファイルの一覧と残数（`grace: N file(s) remaining`）、対象のないエントリを出す
- `reason`が空・欠落、上限が無いか正の整数でないエントリは無視し、`doc-lint`の警告に理由を出す（黙って除外しない）

### Migrating removed settings

廃止した設定を持つ`.doc-lint.toml`は、次のとおり書き換える（書き換えるまでエラーが毎回出る）。

1. `exempt_size`: `doc-lint`（手動）または`measure-doc-size`でファイルの現在の大きさを測り、ファイルごとに`[[grace]]`を
   書く。`path`は元のglob、`max_lines`・`max_tokens`は現在の大きさより少し上、`reason`は長くてよい理由（空は不可）にする
2. `exempt_frontmatter`: frontmatter（`description`）を付ける。`AGENTS.md`・`CLAUDE.md`は組み込みで除外済み。ツールが
   そのまま読み込むなど付けられないものだけ、`[[exclude]]`に理由つきで書く
3. `exempt_all`: 自分の文書ではないものだけ`[[exclude]]`に書き換える。自分の文書は検査対象に戻す

### Deviation log and Doc-Lint-Override

警告ごとに`~/.local/state/doc-lint/deviations.log`（リポジトリ外。ディレクトリは自動作成）へTSVで追記する。
列は、ISO8601時刻・リポジトリ名（worktreeでも本体のリポジトリ名）・ファイル（リポジトリ基準の相対パス）・検査名
（`lines`・`tokens`・`frontmatter`・`size-bytes`）・値・上限（frontmatterは`-`）。ファイルの内容は記録しない。
「あと少しでブロック」と猶予の警告は記録しない。`hooks.skip-policy-check`でフックを外したcommitは、`commit-msg`が1commitに
つき1行、検査名`skip-policy-check`・ファイル`-`・値（ステージされたMarkdownの数）・上限`-`で記録する。
月次の棚卸し（`measure-doc-size.py --inventory`）は、`CFG!`列（`.doc-lint.toml`のエラー数）と、
`hooks.skip-policy-check`が有効なリポジトリの一覧を出す。テストでは環境変数`DOC_LINT_LOG`でログの場所を差し替える。

commitメッセージに`Doc-Lint-Override: <理由>`の行があると、`git/hooks/commit-msg`がブロックを回避してcommitを通し、
理由を7列目に付けた行を追記する（pre-commit時の行は残るため、同じ警告が理由なし・理由ありの2行になる。
集計では7列目の有無で区別する）。理由が空なら回避にならない。ブロックされたときの出力にも、この回避方法を表示する。

回帰テストは[scripts/test-doc-lint.sh](../scripts/test-doc-lint.sh)（一時リポジトリ・一時ログのみ。開始日・日程表・
ブロック・警告・猶予・除外・廃止したキーのエラー・スキップの記録・Overrideと、グローバルフック経由でブロックされるcommitが失敗することを含む）。

## vault-move-notes

`scripts/vault-move-notes.py`は、Obsidian Vaultのノート（.md）を`git mv`で移動・改名し、Vault全体の
`[[...]]`のターゲットを書き換える。commitとpushはしない。Python標準ライブラリのみで全OS共通に動かす。

~~~text
vault-move-notes.py [--vault DIR] [--dry-run] [--include-private] OLD NEW [OLD NEW ...]
~~~

- `--vault`の既定は`~/src/github.com/y-marui/obsidian-vault`。パスはVault基準
- 書き換える形は`[[path]]`、`[[path|alias]]`、`[[path#heading]]`、`[[path#^block]]`、`![[path]]`、
  frontmatterの`"[[path]]"`（リスト値を含む）、表内の`\|`。パス付きと最短パス（ファイル名のみ）の両方を扱い、
  名前が変わらず一意なら名前のみのリンクは書き換えない
- `private/**`と`.git/`・`.obsidian/`は既定で読まない・書かない（`--include-private`で`private/`を対象にする）。
  コードフェンスとインラインコードの内部は書き換えず、該当を警告に出す
- 書き込み前にメモリ上で検証し、失敗すると何も書かずに終了コード1で終わる: (1) 変更ファイルの前後差分がリンクの
  ターゲット部分だけ（ターゲットを伏せ字にして完全一致）、(2) 書き換えたリンクが移動先に解決し、変更ファイル内に
  新たな壊れたリンクがない（もともと壊れたリンクは別に報告）、(3) 移動先が存在せず、移動元が存在する
- 書き込み中の失敗は、移動・内容・作成したディレクトリを元に戻す
- `--dry-run`は変更対象ファイルとリンク件数、警告（旧パスを含む`.base`と`.obsidian`配下の参照、コード内の該当）を
  表示し、何も書かない
- 回帰テストは[scripts/test-vault-move-notes.sh](../scripts/test-vault-move-notes.sh)（一時Vaultのみ使う）

## chatgpt-export

`chatgpt-export`は隣接する`chrome-chatgpt-exporter/cli/`のNode.js CLIを起動する薄いラッパー。
CLIは拡張のリポジトリで管理し、dotfilesへ変換・通信処理を複製しない。
`CHATGPT_EXPORTER_ROOT`で取得済みリポジトリの場所を指定できる。Node.js 22.12以上が必要。
対象OSはmacOSとLinuxだけ。同じJSエントリーポイントを直接起動する。
CLIは専用プロファイルのChrome・Brave・EdgeにCLI専用ビルド（`stage/cli/`）の拡張を読み込み、CDPで制御する
（Native Messagingホストは廃止）。通常プロファイルのブラウザには触れない。

- `setup --browser chrome|brave|edge`: 専用プロファイルのブラウザを起動し、ChatGPTのログイン画面を開く（初回だけユーザーが実行）。`stage/cli/`の読み込みとログインは専用ブラウザで行う。
- `doctor --json`: 専用ブラウザと拡張の接続を確認する。失敗は終了コード3。
- `capture URL --output FILE --json`: 専用ブラウザの拡張に保存済み会話のZIP作成を依頼し、未使用の出力先へ保存する。自動作成した取得用タブだけを開閉する。
- 終了コード0は転送成功であり完全性の保証ではない。原本・補足・取得レポートの照合はスキルが行う。終了コード2は引数・保存先エラー、3は手動エクスポートが必要。

Obsidian保存系スキルは、提供済みZIP・展開資料を優先し、なければ接続済みCLIを使う。
未導入・未接続・ログイン切れ・クラウド等では会話を開くリンクを提示し、ユーザーへ
ChatGPT Exporterの素材ZIPの作成と受け渡しを依頼する。取得にComputer Useは使わない。
詳細な導入・通信・復旧手順は拡張リポジトリの`docs/cli.md`を正本とする。
