# Dependencies for this config.
#
# Not run by chezmoi. Install with:
#   brew bundle --file="$(chezmoi source-path)/Brewfile"
#
# macOS only -- Homebrew on a Mac is the one supported install path (the
# repo's scope; see README).

# --- editor ---------------------------------------------------------------
tap "eugenioenko/ttt"
brew "eugenioenko/ttt/ttt"   # stock; trust this formula explicitly during setup

# --- search ---------------------------------------------------------------
brew "ripgrep"              # agent/shell search and ttt workspace search
brew "fzf"                  # shell fuzzy-find: Ctrl-R/Ctrl-T/Alt-C

# --- shell quality of life ----------------------------------------------
# Guarded blocks in ~/.zshrc source these after compinit; a machine without
# them just skips the feature. zsh-syntax-highlighting MUST be sourced last
# in ~/.zshrc (it wraps ZLE widgets at load time).
brew "zsh-autosuggestions"     # fish-style ghost-text suggestions from history
brew "zsh-syntax-highlighting" # live command-validity coloring (red before Enter)

# --- git / review ---------------------------------------------------------
brew "lazygit"              # standalone Git UI
brew "git-delta"            # pager for `git diff` and lazygit; set in ~/.gitconfig
brew "gh"                   # REQUIRED to clone this private repo -- see README

# --- python ---------------------------------------------------------------
brew "uv"                   # envs and packaging

# --- runtime --------------------------------------------------------------
brew "node"                 # Pi and the repo's JavaScript test harnesses
brew "fastfetch"            # banner in ~/.zshrc (guarded, optional)

# --- coding agent ---------------------------------------------------------
# pi, the terminal coding agent. homebrew/core carries the formula (it wraps
# the same npm package, kept in its own keg under libexec, and depends on
# `node`), so it upgrades with everything else -- `brew upgrade`, never
# `pi update`, which would write into a brew-owned keg. Do NOT go back to
# `npm install -g`: both want to own /opt/homebrew/bin/pi, and whichever
# lands second leaves the other shadowed or the symlink gone entirely.
# Unpinned = latest, matching the brew entries; `pi --version` shows what
# landed. Config and model defaults come from chezmoi
# (~/.pi/agent/settings.json); the Z.ai API key lives in ~/.zsh/secrets.zsh
# with the other secrets -- see README, new-machine step 5.
brew "pi-coding-agent"

# --- remote session continuity --------------------------------------------
# tmux keeps sessions alive across disconnects: leave the desk, reattach
# from a phone over SSH (README "Picking up from another device"). 3.5+ is
# needed for extended-keys-format csi-u in ~/.tmux.conf; without those
# settings pi's Shift+Enter collapses to plain Enter under tmux.
brew "tmux"

# --- macOS: the GUI pieces -----------------------------------------------
# The zsh prompt and lazygit use Nerd Font glyphs. Ghostty ships one as its
# default face, but Terminal.app and iTerm2 do not — without setting the
# font there by hand, glyphs show as placeholder boxes. Ghostty is the
# terminal this setup standardizes on; the colors it renders come from
# this repo's own theme mirror (themes/), so the app is NOT a
# prerequisite for `chezmoi apply`.
cask "font-jetbrains-mono-nerd-font"
cask "ghostty"
# The desktop Herdr is the only supported Herdr UI. Its herdr-core backend
# is set up through the app, not the unrelated legacy `herdr` formula.
# chezmoi manages only app preferences; see docs/herdr.md for first launch.
cask "herdr-app"
