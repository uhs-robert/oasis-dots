#!/usr/bin/env bash
# Language runtimes and developer tooling: fnm/pnpm/bun/go/deno, the CodeRabbit CLI, tmuxifier, the git identity, and the Neovim config and plugins.

install_devtool_nodejs() {
  if command -v fnm &>/dev/null; then
    warn "fnm already present, skipping"
    return
  fi
  info "Installing fnm (node version manager)..."
  sudo pacman -S --needed --noconfirm fnm
  success "fnm installed, run: fnm install --lts"
}

install_devtool_pnpm() {
  if command -v pnpm &>/dev/null; then
    warn "pnpm already present, skipping"
    return
  fi
  info "Installing pnpm..."
  curl -fsSL https://get.pnpm.io/install.sh | sh -
  success "pnpm installed"
}

install_devtool_bun() {
  if command -v bun &>/dev/null; then
    warn "bun already present, skipping"
    return
  fi
  info "Installing bun..."
  curl -fsSL https://bun.sh/install | bash
  success "bun installed"
}

install_devtool_go() {
  if command -v go &>/dev/null; then
    warn "go already present, skipping"
    return
  fi
  info "Installing Go..."
  sudo pacman -S --needed --noconfirm go
  success "Go installed"
}

install_devtool_deno() {
  if command -v deno &>/dev/null; then
    warn "deno already present, skipping"
    return
  fi
  info "Installing deno..."
  curl -fsSL https://deno.land/install.sh | sh
  success "deno installed"
}

# The installer is the official unpinned one-liner. An existing install is never re-run; `coderabbit update` updates it.
# CR_CLI_SKIP_LOGIN keeps the installer from prompting for a login mid-install.
# A failed download returns 0: install.sh runs under set -e, so a nonzero here would stop the whole install.
install_devtool_coderabbit() {
  if command -v coderabbit &>/dev/null; then
    warn "coderabbit already present, skipping"
    return
  fi
  info "Installing the CodeRabbit CLI..."
  # pipefail in a subshell: without it a failed download pipes nothing into sh, which succeeds, and the install would be reported.
  if ! (
    set -o pipefail
    curl -fsSL https://cli.coderabbit.ai/install.sh | CR_CLI_SKIP_LOGIN=1 sh
  ); then
    warn "coderabbit install failed, run: curl -fsSL https://cli.coderabbit.ai/install.sh | sh"
    return 0
  fi
  success "coderabbit installed, run: coderabbit auth login"
}

# gh-dash is a gh extension, not a package, and `gh extension install` needs a logged-in gh. A fresh machine is
# usually not logged in yet during install, so that case prints the two commands instead of failing the install.
# Every handled failure returns 0: install.sh runs under set -e, so a nonzero here would stop the whole install.
install_devtool_gh_dash() {
  if ! command -v gh &>/dev/null; then
    warn "gh-dash needs the GitHub CLI (gh), skipping"
    return 0
  fi
  if [[ $(gh extension list 2>/dev/null) == *dlvhdr/gh-dash* ]]; then
    warn "gh-dash already present, skipping"
    return
  fi
  if ! gh auth status &>/dev/null; then
    warn "gh is not logged in, run: gh auth login && gh extension install dlvhdr/gh-dash"
    return
  fi
  info "Installing gh-dash..."
  if ! gh extension install dlvhdr/gh-dash; then
    warn "gh-dash install failed, run: gh extension install dlvhdr/gh-dash"
    return 0
  fi
  success "gh-dash installed, open it with: gh dash"
}

# Presents an fzf picker of optional runtimes and dispatches to the right installer.
install_dev_tools() {
  echo ""
  if [[ $OPT_YES -eq 1 ]]; then
    info "Optional developer runtimes: none selected (--yes)"
    return
  fi
  info "Optional developer runtimes (Tab to select, Enter to confirm):"
  mapfile -t selected < <(
    read_ini_section devtools.ini TOOLS | fzf --multi --prompt="dev tools> " --no-info
  )
  [[ ${#selected[@]} -eq 0 ]] && return
  for tool in "${selected[@]}"; do
    case "$tool" in
    nodejs) install_devtool_nodejs ;;
    pnpm) install_devtool_pnpm ;;
    bun) install_devtool_bun ;;
    go) install_devtool_go ;;
    deno) install_devtool_deno ;;
    coderabbit) install_devtool_coderabbit ;;
    gh-dash) install_devtool_gh_dash ;;
    *) warn "Unknown dev tool: $tool, skipping" ;;
    esac
  done
}

bootstrap_tmuxifier() {
  info "Bootstrapping tmuxifier..."
  if [[ -d "$HOME/.tmuxifier" ]] || [[ -L "$HOME/.tmuxifier" ]] || [[ -e "$HOME/.tmuxifier" ]]; then
    warn "tmuxifier already present, skipping"
    return
  fi
  git clone https://github.com/jimeh/tmuxifier.git "$HOME/.tmuxifier"
  success "tmuxifier installed"
}

# Writes ~/.config/git/identity when absent; the tracked git config includes it.
setup_git_identity() {
  local file="$HOME/.config/git/identity" name email
  [[ -e "$file" ]] && return 0
  if [[ $OPT_YES -eq 1 ]]; then
    warn "No git identity at $file, set user.name and user.email there"
    return
  fi
  # A blank answer or end of input skips the identity. read returns 1 at end of input, which would stop the install.
  read -rp "Git user.name (blank to skip): " name || name=""
  [[ -n "$name" ]] || return 0
  read -rp "Git user.email: " email || email=""
  [[ -n "$email" ]] || return 0
  mkdir -p "$(dirname "$file")"
  printf '[user]\n\tname = %s\n\temail = %s\n' "$name" "$email" >"$file"
  success "Wrote git identity to $file"
}

# Points this repo's git at lib/git-hooks. An existing core.hooksPath belongs to someone else's setup, so it is kept.
setup_git_hooks() {
  local current
  current=$(git -C "$DOTFILES_DIR" config --get core.hooksPath || true)
  if [[ -n $current && $current != lib/git-hooks ]]; then
    warn "core.hooksPath is already $current, left alone (lib/git-hooks keeps the doc tables current)"
    return 1
  fi
  git -C "$DOTFILES_DIR" config core.hooksPath lib/git-hooks
  success "Git hooks set to lib/git-hooks"
}

# Set NVIM_CONFIG_REPO to owner/name or a git URL to use a different config; an existing ~/.config/nvim is kept.
install_nvim_config() {
  local spec="${NVIM_CONFIG_REPO:-$GITHUB_ORG/neovim}"
  local dest target="$HOME/.config/nvim"
  dest="$REPOS_DIR/$(basename "$spec" .git)"
  if [[ -e "$target" ]]; then
    warn "$target already exists, skipping Neovim config"
    return
  fi
  # A dangling link is left over from an older layout, never a config worth keeping.
  if [[ -L "$target" ]]; then
    rm -f "$target"
    warn "Replaced dangling $target"
  fi
  ensure_repo "$spec" personal
  [[ -d "$dest" ]] || return 0
  enable_repo_hooks
  mkdir -p "$HOME/.config"
  ln -s "$dest" "$target"
  success "Linked $dest → $target"
}

bootstrap_neovim() {
  info "Bootstrapping Neovim plugins..."
  if ! command -v nvim &>/dev/null; then
    warn "nvim not in PATH, skipping plugin bootstrap"
    return
  fi
  nvim --headless "+Lazy! sync" +qa 2>/dev/null || true
  success "Neovim plugins synced"
}
