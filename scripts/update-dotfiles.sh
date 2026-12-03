#!/usr/bin/env bash
set -euo pipefail

dotfiles_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ ! -d "${dotfiles_dir}/.git" ]]; then
  echo "error: ${dotfiles_dir} is not a Git repository" >&2
  exit 1
fi

update_repo() {
  local repo_dir="$1" label="$2" status
  status="$(git -C "${repo_dir}" status --short)" || return
  if [[ -n "${status}" ]]; then
    echo "  SKIP    ${label} pull (working tree has local changes)"
  elif git -C "${repo_dir}" rev-parse --verify '@{upstream}' >/dev/null 2>&1; then
    git -C "${repo_dir}" pull --ff-only || return
    echo "  UPDATE  ${label} (${repo_dir})"
  else
    echo "  SKIP    ${label} pull (upstream is not configured)"
  fi
}

update_repo "${dotfiles_dir}" dotfiles

if [[ "$(uname -s)" == Darwin && -e "${dotfiles_dir}-private/.git" ]]; then
  update_repo "${dotfiles_dir}-private" dotfiles-private ||
    echo "  WARNING dotfiles-private の同期に失敗しました。ローカルの設定を使います。" >&2
fi

# Existing links reflect file edits immediately, but rerunning the installer also
# applies links that were added by the update.
bash "${dotfiles_dir}/scripts/install.sh"

if [[ "$(uname -s)" == "Darwin" ]]; then
  bash "${dotfiles_dir}/bin/unix/dots" ai update ||
    echo "  WARNING スキルの更新に失敗しました。dots ai update で再試行できます。" >&2
  bash "${dotfiles_dir}/macos/setup_dots_check_launchagent.sh" install
  bash "${dotfiles_dir}/macos/setup_museum_status_launchagent.sh" install
fi
