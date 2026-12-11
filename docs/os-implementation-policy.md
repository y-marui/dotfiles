---
description: bin/・scripts/ のスクリプトを OS 別（unix は bash/zsh、Windows は PowerShell）に実装・対応づける規則。*.cmd シム、bin の分離、parity チェックの例外
---

# OS-Specific Implementation Policy: Details

`AI_CONTEXT.md` の「OS-Specific Implementation Policy」のうち、本文に置かない詳細。
macOS / Raspberry Pi は zsh / bash / sh、Windows は PowerShell でネイティブに実装する、という基本方針は `AI_CONTEXT.md` に置く。

- 他 OS 向けの実装（bash スクリプト等）を `*.cmd` 等のラッパー経由で別 OS から
  呼び出す設計は避け、各 OS のネイティブシェルで書き直す
  （例: `bin/windows/dots.ps1` は `bin/unix/dots`（bash版）のロジックをPowerShellに
  移植したもの。`bin/windows/*.ps1` は全てこのパターン）
- Windows で bare コマンド名（拡張子なし）から呼べるようにするには `*.cmd` シムが必須。
  `$env:PATHEXT` に `.PS1` は含まれておらず、`pwsh -File` を呼ぶだけの薄い `*.cmd`
  （`bin/windows/dots.cmd` 等）と併置する構成にする。これは PowerShell の意図的な
  セキュリティ設計（なりすまし実行やダブルクリックでの誤実行を防ぐため）であり
  回避すべきではない
- `bin/unix/`（拡張子なしのbash/zshスクリプト）と `bin/windows/`（`*.ps1` + `*.cmd`）
  は別ディレクトリに分離する。同じ `bin/` に混在させると、Unix側で `bin` 全体を
  `~/.local/bin/dotfiles` へリンクした際に `*.cmd` が紛れ込んでしまうため
- **コマンドは原則両OSに実装し、`bin/unix/` と `bin/windows/` の対応関係を保つ**
  （片方専用は明確な理由がある場合のみ許容: 例 `install-my-apps` はmacOS専用の
  .appインストーラー）。`scripts/check-bin-parity.sh` が pre-commit でこの対応
  関係を検証する。片方専用にする場合はスクリプト内の `EXCEPTIONS` に理由を追記する
- `bin/` 以外の `.sh`/`.ps1` も同様に対応関係を保つのが原則。OS固有で片方にしか
  存在しないと分かっているもの（macOS/Raspberry Pi専用スクリプト、Windows専用の
  `dots.ps1` 未実装サブコマンド向けスクリプト等）だけ、理由付きで例外にする。
  `scripts/check-sh-ps1-parity.sh` が pre-commit でこの対応関係を検証する。
  片方専用にする場合はスクリプト内の `EXCEPTIONS` に理由を追記する
