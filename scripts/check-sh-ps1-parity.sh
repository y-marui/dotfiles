#!/usr/bin/env bash
set -euo pipefail

# scripts/check-sh-ps1-parity.sh
# リポジトリ全体（bin/ を除く）で .sh と .ps1 の対応関係を検証する。
# bin/ のコマンド対応は scripts/check-bin-parity.sh が別途担当する
# （bin/unix は拡張子なし、bin/windows は *.ps1+*.cmd という命名規則が異なるため）。
#
# Windows 向けスクリプトは PowerShell でネイティブに実装する方針のため
# （AI_CONTEXT.md の「OS 別実装の方針」参照）、原則すべての .sh に対応する
# .ps1 を用意すること。OS 固有で片方にしか存在しないと分かっているファイルだけ、
# 理由付きで EXCEPTIONS に列挙する。

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 相対パス（.sh または .ps1）:対応するスクリプトが不要な理由
# bash 3.2（macOS標準）は連想配列(declare -A)未対応のため key:value 文字列で代用
EXCEPTIONS=(
  "ghq/get.sh:macOS専用（host/role が work の端末の取得。Windowsを work にする場合に get.ps1 を追加する）"
  "scripts/host-role.sh:macOS専用（ghq/get.sh と pipx/apply_pipxfile.sh が source する役割判定。Windows対応時に host-role.ps1 を追加する）"
  "scripts/test-ghq-get.sh:macOS専用（ghq/get.sh の回帰テスト）"
  "scripts/test-install-my-apps.sh:macOS専用（install-my-apps は macOS 専用で、hdiutil で DMG を作って検証する）"
  "scripts/test-ghq-build-deploy.sh:macOS専用（bin/unix/ghq-build-deploy の回帰テスト。ghq-build-deploy自体がmacOS専用のため対のWindows実装はない）"
  "macos/apply_brewpin.sh:macOS専用（Homebrew）"
  "macos/apply_brewfile.sh:macOS専用（Homebrew）"
  "macos/apply_dockfile.sh:macOS専用（Dock）"
  "macos/apply_keyboard_shortcuts.sh:macOS専用（アプリケーションショートカット）"
  "macos/defaults.sh:macOS専用（macOS defaults）"
  "macos/diff_brewpin.sh:macOS専用（Homebrew）"
  "macos/diff_brewfile.sh:macOS専用（Homebrew）"
  "macos/diff_dockfile.sh:macOS専用（Dock）"
  "macos/diff_keyboard_shortcuts.sh:macOS専用（アプリケーションショートカット）"
  "macos/dots-check-monitor.sh:macOS専用（LaunchAgent・通知）"
  "macos/dots-check-monitor-popup.sh:macOS専用（LaunchAgent・通知）"
  "macos/merge_keyboard_shortcuts.sh:macOS専用（アプリケーションショートカット）"
  "macos/prune_keyboard_shortcuts.sh:macOS専用（アプリケーションショートカット）"
  "macos/museum-status-refresh.sh:macOS専用（LaunchAgent・Glance Task AppleScript連携）"
  "macos/sync_brewfile.sh:macOS専用（Homebrew）"
  "macos/sync_dockfile.sh:macOS専用（Dock）"
  "macos/sync_keyboard_shortcuts.sh:macOS専用（アプリケーションショートカット）"
  "macos/setup_actions_runner.sh:macOS専用（LaunchDaemon・self-hosted runner）"
  "windows/setup_actions_runner.ps1:Windows専用（Windows サービス・self-hosted runner）"
  "scripts/setup-user-path.ps1:Windows専用（ユーザーPATH。macOS/Linuxは bin/unix をシェル設定でPATHに通す）"
  "macos/setup_dots_check_launchagent.sh:macOS専用（LaunchAgent）"
  "macos/setup_museum_status_launchagent.sh:macOS専用（LaunchAgent）"
  "macos/update_brewpin_cache.sh:macOS専用（Homebrew）"
  "macos/update_brewcache.sh:macOS専用（Homebrew）"
  "macos/update_dockcache.sh:macOS専用（Dock）"
  "macos/update_keyboard_shortcuts_cache.sh:macOS専用（アプリケーションショートカット）"
  "rpi/apply_packages.sh:Raspberry Pi専用"
  "rpi/setup_gpg_agent.sh:Raspberry Pi専用"
  "rpi/setup_pwm_fan.sh:Raspberry Pi専用（GPIO12ケースファン）"
  "rpi/repos/setup_claude-code.sh:Raspberry Pi専用"
  "rpi/repos/setup_docker.sh:Raspberry Pi専用（Docker公式Debianリポジトリ）"
  "rpi/bootstrap-platform.sh:Raspberry Pi専用（Trixieホスト基盤）"
  "rpi/repos/setup_tailscale.sh:Raspberry Pi専用"
  "rpi/setup_zellij.sh:Raspberry Pi専用"
  "rpi/setup_zsh.sh:Raspberry Pi専用"
  "scripts/setup-prezto.sh:zpreztoはWindowsで未使用"
  "scripts/update-prezto.sh:zpreztoはWindowsで未使用"
  "scripts/update-rpi-homebridge.sh:Raspberry Pi専用"
  "scripts/test-rpi-homebridge-update.sh:Raspberry Pi専用更新処理の副作用なし回帰テスト"
  "scripts/check-bin-parity.sh:pre-commit専用ツール。git-bash経由で全OS共通実行"
  "scripts/check-sh-ps1-parity.sh:pre-commit専用ツール。git-bash経由で全OS共通実行"
  "scripts/check-skills.sh:make専用ツール。git-bash経由で全OS共通実行"
  "scripts/cloud-bootstrap.sh:Claude Codeクラウドセッション（Linux VM）専用"
  "scripts/test-cloud-bootstrap.sh:Claude Codeクラウドセッション専用処理の副作用なし回帰テスト"
  "scripts/check-dots-verb-table.sh:pre-commit専用ツール。git-bash経由で全OS共通実行（Unix側テーブルを正本にWindows側も検証する）"
  "scripts/test-codex-plugin.sh:TODO: ai/codex/plugin/diff.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-dots-verbs.sh:TODO: dots.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/check-ai-context-reference.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-charter-ci-template.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-charter-doc-links.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-charter-subtree-edit.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-cloud-skill-schedule-removal.sh:pre-commit専用ツール。git-bash経由で全OS共通実行"
  "scripts/check-conventional-commit.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-dotenv-gitignore.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-language-pair-footer.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-language-pair-sync.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-license-exists.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-local-charter-version.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-markdown-heading-language.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-python-package-management.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/check-readme-placeholders.sh:dev-charterのpre-commitフック。git-bash経由で全OS共通実行"
  "scripts/init-host.sh:make専用ツール。git-bash経由で全OS共通実行"
  "scripts/setup-private.sh:make専用ツール（gh CLI依存）。git-bash経由で全OS共通実行"
  "scripts/test-git-sweep.sh:TODO: bin/windows/git-sweep.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-git-fork-sync.sh:TODO: bin/windows/_git-fork-lib.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-git-pull-all.sh:TODO: bin/windows/git-pull-all.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-ghq-pull-update-sweep.sh:TODO: bin/windows/ghq-pull.ps1・ghq-update.ps1・ghq-sweep.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-ghq-status.sh:TODO: bin/windows/ghq-status.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-obsidian-project-home.sh:TODO: bin/windows/obsidian-project-home.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/test-claude-perms-windows.sh:bin/windows/claude-perms.ps1とbin/unix/claude-permsの出力一致を確認する比較テスト（PowerShell版の回帰テストそのもの。pwsh・jqが無い環境では何もしない）"
  "scripts/test-my-hosts.sh:macOS実行元専用（bin/unix/my-hostsはWindows版を作らない）"
  "scripts/test-ghq-keep-up-to-date.sh:TODO: ghq/keep-up-to-date.ps1向けのPowerShell回帰テストは、pwsh実行環境で動作確認できるようになってから追加する"
  "scripts/run_quiet_hook.sh:Claude Codeフックはbash経由で実行される前提のためOS問わず動作"
  "scripts/test-git-lfs-hooks.sh:git/hooks（POSIX sh）の回帰テスト。フックはgit-bash経由で全OS共通実行のためテストも共通"
  "scripts/test-run-quiet-hook.sh:run_quiet_hook.shの回帰テスト。フック本体と同じくbash経由で全OS共通実行"
  "scripts/test-measure-doc-size.sh:measure-doc-size.pyはPython標準ライブラリのみで全OS共通実行のため、bash経由の回帰テストも共通"
  "scripts/test-doc-lint.sh:doc-lint.pyはPython標準ライブラリのみで、グローバルフック（bash）から全OS共通に実行するため回帰テストも共通"
  "scripts/test-vault-move-notes.sh:vault-move-notes.pyはPython標準ライブラリのみで全OS共通実行のため、bash経由の回帰テストも共通"
  "ai/claude/hooks/status.sh:Claude Codeのstatuslineはbash経由で実行される前提のためOS問わず動作"
  "npm/apply_npmfile.sh:TODO: dots.ps1がnpmサブコマンド未実装のため未移植"
  "npm/diff_npmfile.sh:TODO: dots.ps1がnpmサブコマンド未実装のため未移植"
  "npm/prune_npmfile.sh:TODO: dots.ps1がnpmサブコマンド未実装のため未移植"
  "npm/sync_npmfile.sh:TODO: dots.ps1がnpmサブコマンド未実装のため未移植"
  "npm/update_npmcache.sh:TODO: dots.ps1がnpmサブコマンド未実装のため未移植"
  "pipx/apply_pipxfile.sh:TODO: dots.ps1がpipxサブコマンド未実装のため未移植"
  "pipx/diff_pipxfile.sh:TODO: dots.ps1がpipxサブコマンド未実装のため未移植"
  "pipx/prune_pipxfile.sh:TODO: dots.ps1がpipxサブコマンド未実装のため未移植"
  "pipx/sync_pipxfile.sh:TODO: dots.ps1がpipxサブコマンド未実装のため未移植"
  "pipx/update_pipxcache.sh:TODO: dots.ps1がpipxサブコマンド未実装のため未移植"
  "ai/_common.ps1:ai/配下の *.ps1 が dot source する共通関数。bash 版は各スクリプトに python3 を埋め込んでいるため対の .sh はない"
  "scripts/setup-gsudo.ps1:gsudoはWindows専用ツールのセットアップ"
  "scripts/setup-jq.ps1:jqの導入はWindowsのみ自動化（macOSはBrewfileでbrewが管理）"
  "scripts/update-windows.ps1:Windows専用の追加更新処理。役割の異なるOS別スクリプト（update-rpi-homebridge.sh等）に相当するため対のunix実装なし"
  "terminal/powershell/profile.ps1:PowerShellプロファイル本体。zshrc等と役割が異なる設定ファイルのため対応不要"
  "windows/apply_wingetpin.ps1:Windows専用（winget）。macOSのBrewfile-pin相当だがパッケージマネージャーが異なるため対のunix実装なし"
  "windows/diff_wingetpin.ps1:Windows専用（winget）。macOSのBrewfile-pin相当だがパッケージマネージャーが異なるため対のunix実装なし"
  "windows/update_wingetpin_cache.ps1:Windows専用（winget）。macOSのBrewfile-pin相当だがパッケージマネージャーが異なるため対のunix実装なし"
)

_exception_key() {
  printf '%s' "${1%%:*}"
}

_is_exception() {
  local needle="$1" entry
  for entry in "${EXCEPTIONS[@]}"; do
    [[ "$(_exception_key "${entry}")" == "${needle}" ]] && return 0
  done
  return 1
}

missing_ps1=()
while IFS= read -r -d '' f; do
  rel="${f#./}"
  [[ "${rel}" == bin/* ]] && continue
  _is_exception "${rel}" && continue
  ps1="${rel%.sh}.ps1"
  [[ -f "${DOTFILES_DIR}/${ps1}" ]] || missing_ps1+=("${rel}")
done < <(cd "${DOTFILES_DIR}" && find . -name "*.sh" -not -path "./.git/*" -not -path "./.venv/*" -not -path "./.claude/worktrees/*" -print0)

missing_sh=()
while IFS= read -r -d '' f; do
  rel="${f#./}"
  [[ "${rel}" == bin/* ]] && continue
  _is_exception "${rel}" && continue
  sh="${rel%.ps1}.sh"
  [[ -f "${DOTFILES_DIR}/${sh}" ]] || missing_sh+=("${rel}")
done < <(cd "${DOTFILES_DIR}" && find . -name "*.ps1" -not -path "./.git/*" -not -path "./.venv/*" -not -path "./.claude/worktrees/*" -print0)

# EXCEPTIONS に列挙されているが実在しない、または不要になったパスを検出
# （ファイルの削除・移動時の登録漏れ防止）
stale=()
for entry in "${EXCEPTIONS[@]}"; do
  rel="$(_exception_key "${entry}")"
  [[ -f "${DOTFILES_DIR}/${rel}" ]] || stale+=("${rel}")
done

status=0

if [[ ${#missing_ps1[@]} -gt 0 ]]; then
  echo "エラー: 対応する .ps1 がありません（不要なら scripts/check-sh-ps1-parity.sh のEXCEPTIONSに理由付きで追加）:" >&2
  printf '  %s\n' "${missing_ps1[@]}" >&2
  status=1
fi

if [[ ${#missing_sh[@]} -gt 0 ]]; then
  echo "エラー: 対応する .sh がありません（不要なら scripts/check-sh-ps1-parity.sh のEXCEPTIONSに理由付きで追加）:" >&2
  printf '  %s\n' "${missing_sh[@]}" >&2
  status=1
fi

if [[ ${#stale[@]} -gt 0 ]]; then
  echo "エラー: EXCEPTIONS に存在しないパスが登録されています（削除または修正してください）:" >&2
  printf '  %s\n' "${stale[@]}" >&2
  status=1
fi

if [[ "${status}" -eq 0 ]]; then
  echo "OK: .sh と .ps1 の対応に問題ありません"
fi

exit "${status}"
