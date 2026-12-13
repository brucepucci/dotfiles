#!/usr/bin/env bash
# smoke-test.sh — from-scratch test of this dotfiles repo. No VM required.
#
# Applies the repo into a pristine throwaway HOME (exactly what a new
# machine receives), then exercises the result the way real sessions hit it:
#
#   1. chezmoi apply renders the full tree, from nothing
#   2. a fresh login shell (any new terminal window) gets the prompt,
#      shared HISTFILE, brew PATH, aliases and completion
#   3. a pre-unification Ghostty window (ZDOTDIR pointing at the legacy
#      directory) is repaired by the redirect guard
#   4. an SSH session gets the user@host prompt segment
#   5. history written in one shell is visible in a brand-new shell
#   6. ghostty's config contains no shell settings, and secrets are not
#      applied
#   7. the prompt's git-state markers keep their spacing in every state
#      (clean / staged / both) -- each marker carries its own leading space
#   8. exactly one blank line lands between command output and the next
#      prompt -- and none before the first prompt, on empty prompts, or
#      after `clear`
#   9. app appearance defaults and exact retirement of old managed themes
#  11. the tmux config renders with pi's requirements intact: extended
#      keys (Shift+Enter survives the tmux layer), OSC 52 clipboard,
#      truecolor passthrough, mouse-wheel copy-mode scrollback, status-bar
#      window separator — file-shape only; no tmux binary needed
#  12. pi runs directly with unchanged arguments, even with the retired
#      force-wrap override set; the Homebrew self-update guard still runs
#  13. desktop Herdr: app cask, telemetry off, word keys, legacy retirement,
#      runtime preservation and import boundaries (no app/core needed)
#  14. the shell integrations' shape: fzf + autosuggestions + syntax
#      highlighting blocks render after compinit, ghost text uses indexed
#      color 8 (no hex), and zsh-syntax-highlighting is the LAST source in
#      ~/.zshrc -- the absent-formula branch is what CI exercises live
#  18. the suggestion keys: ctrl+enter runs the suggestion as-is,
#      ctrl+option+enter accepts without running (ghostty's
#      modifyOtherKeys csi bytes, plus csi-u twins for tmux
#      forwarding), all no-ops otherwise and every other chord stock
#      (option+enter keeps self-insert-unmeta; ctrl-w kills a word,
#      ctrl-b moves a char, ctrl-l clears); option+forward-delete
#      (fn+Delete) and its esc-prefix twin kill the next word (pi
#      parity) and forward-delete kills a char -- live bindings
#      asserted only where the formula exists, shape always
#  19. the project-local chezmoi-runbook skill: valid frontmatter and links
#      to AGENTS.md + docs/developing.md, no copied command blocks, never
#      installed to HOME. When pi is present its real resource loader proves
#      repo/subdirectory discovery, unrelated-project exclusion, and trust gating
#  20. the clipboard helpers: clipcopy/clippaste -- the oh-my-zsh
#      commands, reimplemented for the repo's one platform against
#      pbcopy/pbpaste -- round-trip a pipe and a file argument
#      byte-exactly, and every error branch fails loudly: bare (no
#      pipe, no file), directory, unreadable/missing, multiple file
#      arguments, plus -h/--help printing usage -- exercised with fake
#      pbcopy/pbpaste shims so a run on the developer's own Mac never
#      touches the real clipboard
#  21. ttt: choose a blocking editor with deterministic PATH fixtures;
#      pin built-in Ukiyo-e and retire the old theme without changing other preferences;
#      retire only shipped Neovim files, not user config or runtime
#
#  22. the former global runbook, retired code review skill and update extension:
#      absent on fresh installs; apply removes old installed copies without
#      touching unrelated user skills or extensions
#
#  23. personal skills: native install without a checkout; one-time removal of
#      legacy links, conflict handling, and explicit-only Pi discovery
#
# What this deliberately does NOT cover: brew bundle installs, GUI behavior
# of Ghostty/Terminal/iTerm2. For those, see docs/developing.md's test
# pyramid (a disposable macOS VM via tart).
#
# Usage: scripts/smoke-test.sh (macOS only). No editor or network required.

set -euo pipefail

SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-smoke.XXXXXX")"
NEWHOME="$WORK/home"
mkdir -p "$NEWHOME"
trap 'rm -rf "$WORK"' EXIT

step() { printf '\n== %s\n' "$1"; }
ok()   { printf '  ok  %s\n' "$1"; }
die()  { printf '  FAIL %s\n' "$1" >&2; exit 1; }

# Run zsh the way a terminal emulator spawns it: scrubbed environment, the
# stock PATH a fresh login shell starts from. macOS /etc/zprofile
# (path_helper) and our ~/.zprofile rebuild the real PATH from there.
fresh_zsh() {
  env -i HOME="$NEWHOME" TERM=xterm-256color \
      PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
      /bin/zsh -l -i -c "$1" 2>/dev/null
}

# Isolate apply-once markers and other chezmoi state from the real HOME.
chezmoi() {
  command chezmoi --config "$WORK/config/chezmoi.toml" --persistent-state "$WORK/state/chezmoi.db" "$@"
}

# Reject public Git and package install calls.
mkdir -p "$WORK/bin"
REAL_GIT="$(command -v git)"
printf '#!/bin/sh\nfor arg; do\ncase "$arg" in http://*|https://*|git://*|ssh://*|git@*) echo "unexpected network Git invocation" >&2; exit 99;; esac\ndone\nexec "%s" "$@"\n' "$REAL_GIT" > "$WORK/bin/git"
printf '#!/bin/sh\necho "unexpected npx invocation" >&2\nexit 99\n' > "$WORK/bin/npx"
chmod +x "$WORK/bin/git" "$WORK/bin/npx"
export PATH="$WORK/bin:$PATH"

step "chezmoi apply into a pristine HOME"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
[[ -z "$(chezmoi --source "$SOURCE" --destination "$NEWHOME" diff --exclude=scripts)" ]] \
  || die "chezmoi file diff is not empty after apply"
for f in .zshrc .zprofile .config/zsh/ps1.zsh \
         .config/zsh-ghostty/.zshenv .config/ghostty/config \
         .config/herdr-app/settings.json \
         .zsh/secrets.example.zsh .tmux.conf; do
  [[ -f "$NEWHOME/$f" ]] || die "missing $f"
done
# The gitconfig renders gh's credential helper when gh is on the applying
# machine's PATH (lookPath at apply time). The empty `helper =` resets
# helpers inherited from lower scopes (Homebrew's system osxkeychain)
# before adding gh's -- the keychain cannot serve agent/SSH contexts, and
# gh auth setup-git's own write to ~/.gitconfig would be wiped by the
# next apply anyway (this repo owns the file).
if command -v gh >/dev/null 2>&1; then
  grep -qE '^\thelper =$' "$NEWHOME/.gitconfig" \
    || die "~/.gitconfig: gh present but the empty helper reset line is missing"
  grep -qF 'auth git-credential' "$NEWHOME/.gitconfig" \
    || die "~/.gitconfig: gh present but its credential helper did not render"
else
  grep -q 'auth git-credential' "$NEWHOME/.gitconfig" \
    && die "~/.gitconfig: gh absent but a credential helper rendered anyway"
fi
# tmux.conf carries pi's documented requirements plus truecolor.
# Checked by shape so CI needs no tmux binary.
grep -q '^set -g extended-keys on$' "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: extended-keys off -- pi Shift+Enter breaks under tmux"
grep -q '^set -g extended-keys-format csi-u$' "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: extended-keys-format must be csi-u (tmux >= 3.5)"
grep -q '^set -g set-clipboard on$' "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: OSC 52 clipboard off -- yanks never reach remote clients"
grep -qF "set -ga terminal-overrides ',*:RGB'" "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: no truecolor passthrough"
grep -q '^set -g mouse on$' "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: mouse off -- the wheel arrives as arrow keys; no scrollback under tmux"
grep -q '^set -g history-limit 10000$' "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: history-limit not 10000 -- the 2000 default truncates pi sessions"
grep -qF "set -g window-status-format ' | #I:#W#{?window_flags,#{window_flags}, }'" \
  "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: window list blends into the session name -- chezmoi-2 + 0 scans as chezmoi-20"
grep -qF "set -g window-status-current-format ' | #I:#W#{?window_flags,#{window_flags}, }'" \
  "$NEWHOME/.tmux.conf" \
  || die "~/.tmux.conf: current-window entry lacks the separator -- session name blends into the window index"
[[ ! -e "$NEWHOME/.zsh/secrets.zsh" ]] || die "~/.zsh/secrets.zsh was applied"
ok "full tree rendered, diff empty, no secrets applied"

step "editor migration: exact retirement on upgrade"
grep -qx 'tap "eugenioenko/ttt"' "$SOURCE/Brewfile" \
  || die "Brewfile is missing the official ttt tap"
grep -q '^brew "eugenioenko/ttt/ttt"' "$SOURCE/Brewfile" \
  || die "Brewfile needs the fully qualified ttt formula"
if grep -Eq '^brew "(neovim|tree-sitter-cli|lua-language-server|ruff|pyright|ipython|fd)"' "$SOURCE/Brewfile"; then
  die "Brewfile still declares a dependency from the retired editor stack"
fi
[[ ! -e "$NEWHOME/.config/nvim" ]] || die "fresh apply installed Neovim config"
python3 - "$NEWHOME/.config/ttt/settings.json" <<'PY'
import json, sys
from pathlib import Path
settings = Path(sys.argv[1])
assert json.loads(settings.read_bytes()) == {"theme": "ukiyo-e"}
assert not (settings.parent / "themes").exists()
PY
python3 "$SOURCE/scripts/test-ttt-theme-retirement.py"
legacy_editor_files=(.config/nvim/init.lua .config/nvim/lazy-lock.json
  .config/nvim/docs/keymaps.md .config/nvim/lua/bruce/core/theming.lua)
kept_editor_files=(.config/ttt/keybindings.json .config/ttt/themes/personal.json
  .config/ttt/state.json .config/nvim/lua/bruce/core/user.lua
  .local/share/nvim/lazy/user-plugin .local/state/nvim/user-state .cache/nvim/user-cache)
for path in "${legacy_editor_files[@]}" "${kept_editor_files[@]}"; do
  mkdir -p "$(dirname "$NEWHOME/$path")"
  printf '%s\n' "$path" > "$NEWHOME/$path"
done
chezmoi --source "$SOURCE" --destination "$NEWHOME" --dry-run apply
for path in "${legacy_editor_files[@]}"; do
  [[ -f "$NEWHOME/$path" ]] || die "dry-run removed $path"
done
for pass in first repeat; do
  chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
  for path in "${legacy_editor_files[@]}"; do
    [[ ! -e "$NEWHOME/$path" ]] || die "$pass apply left retired $path"
  done
  for path in "${kept_editor_files[@]}"; do
    [[ -f "$NEWHOME/$path" && "$(cat "$NEWHOME/$path")" == "$path" ]] \
      || die "$pass apply changed unmanaged $path"
  done
done
ok "legacy editor files retired; personal settings and runtime preserved"

step "personal skills: fresh install, migration, and repeat apply"
python3 "$SOURCE/scripts/test-pi-skills.py"
python3 - "$SOURCE" "$NEWHOME" <<'PY'
import json, sys
from pathlib import Path
source, home = map(Path, sys.argv[1:])
assert not (home / 'gh/skills').exists(), 'fresh apply must not require or create a checkout'
settings = json.loads((home / '.pi/agent/settings.json').read_text())
assert settings['packages'] == [
    'npm:@gotgenes/pi-permission-system', 'npm:@tintinweb/pi-subagents',
    'npm:@dietrichgebert/ponytail',
], 'managed npm package declarations drifted'
assert not (home / '.pi/agent/npm').exists(), 'apply installed Pi package payloads'
assert 'skills' not in settings, 'explicit Pi paths duplicate auto-discovery'
skills = home / '.agents/skills'
assert sorted(p.name for p in skills.iterdir()) == ['grilling', 'to-spec', 'wait-what']
for skill in skills.iterdir():
    assert skill.is_dir() and not skill.is_symlink(), skill
    text = (skill / 'SKILL.md').read_text()
    assert f'\nname: {skill.name}\n' in text
    assert '\ndisable-model-invocation: true\n' in text
    assert (skill / 'LICENSE').is_file()
    assert (skill / 'agents/openai.yaml').is_file()
assert not (home / '.agents/.skill-lock.json').exists(), 'apply wrote a CLI lock'
assert not (home / '.pi/agent/skills').exists(), 'apply installed duplicate skill copies'
for name in ('issue-tracker', 'triage-labels', 'domain'):
    path = f'docs/agents/{name}.md'
    assert (source / path).is_file(), f'missing project setup: {path}'
    assert path in (source / 'AGENTS.md').read_text(), f'unlinked project setup: {path}'
    assert not (home / path).exists(), f'project setup leaked to HOME: {path}'
PY
cp "$NEWHOME/.pi/agent/settings.json" "$WORK/settings-before"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
cmp -s "$NEWHOME/.pi/agent/settings.json" "$WORK/settings-before" \
  || die "repeat apply changed Pi settings"
ok "native personal skills installed without a checkout; unchanged apply is stable"

step "SSH address book: aliases and credential separation (offline)"
[[ -f "$NEWHOME/.ssh/hosts.conf" ]] || die "missing ~/.ssh/hosts.conf"
[[ "$(stat -f '%Lp' "$NEWHOME/.ssh")" == "700" ]] || die "~/.ssh must be mode 700"
[[ "$(stat -f '%Lp' "$NEWHOME/.ssh/hosts.conf")" == "600" ]] || die "hosts.conf must be mode 600"
[[ ! -e "$NEWHOME/.ssh/config" ]] || die "client-local SSH config was applied"
[[ ! -e "$NEWHOME/.ssh/authorized_keys" ]] || die "server SSH authorization was applied"
python3 "$SOURCE/scripts/test-ssh-address-book.py" "$NEWHOME/.ssh/hosts.conf"
python3 "$SOURCE/scripts/test-ssh-import-boundary.py"
ok "shared aliases rendered privately; custom-named credentials cannot be imported"

step "ghostty config stays free of shell settings"
if grep -E '^[[:space:]]*(command|env)[[:space:]]*=' "$NEWHOME/.config/ghostty/config" >/dev/null; then
  die "ghostty config sets a shell command/env line"
fi
ok "no command=/env= lines"
# The ssh terminfo features line is drift-guarded too: it is what makes
# remote ssh sessions render at all (see docs/ghostty.md).
grep -qF 'shell-integration-features = ssh-env,ssh-terminfo' \
  "$NEWHOME/.config/ghostty/config" \
  || die "ghostty config lost the ssh terminfo features line"
ok "ssh terminfo features line present"

step "app appearance and exact retirement on upgrade"
grep -Fxq 'theme = light:Cursor Light,dark:Vague' "$NEWHOME/.config/ghostty/config" \
  || die "Ghostty must follow system appearance with the built-in theme pair"
! grep -Eq '^[[:space:]]*palette[[:space:]]*=' "$NEWHOME/.config/ghostty/config" \
  || die "Ghostty overrides its built-in palette"
! grep -Eq '"theme"[[:space:]]*:' "$NEWHOME/.pi/agent/settings.json" \
  || die "Pi selects a theme"
[[ "$(git config --file "$NEWHOME/.gitconfig" --get core.pager)" == delta ]] \
  || die "Git does not invoke delta directly"
[[ "$(git config --file "$NEWHOME/.gitconfig" --get interactive.diffFilter)" == 'delta --color-only' ]] \
  || die "Git interactive diff filter does not invoke delta directly"
! git config --file "$NEWHOME/.gitconfig" --get delta.syntax-theme >/dev/null \
  || die "Git config selects a delta syntax theme"
grep -q 'command: delta --paging=never$' "$NEWHOME/.config/lazygit/config.yml" \
  || die "lazygit does not invoke delta directly"
retired_themes=(.local/bin/delta-theme .config/ghostty/themes/dotfiles-{light,dark}
  .pi/agent/themes/dotfiles-{light,dark}.json)
personal_themes=(.config/ghostty/themes/personal .pi/agent/themes/personal.json)
for path in "${retired_themes[@]}" "${personal_themes[@]}"; do
  [[ ! -e "$NEWHOME/$path" ]] || die "fresh apply installed $path"
  mkdir -p "$(dirname "$NEWHOME/$path")"
  printf '%s\n' "$path" > "$NEWHOME/$path"
done
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
for path in "${retired_themes[@]}"; do
  [[ ! -e "$NEWHOME/$path" ]] || die "upgrade left retired $path"
done
for path in "${personal_themes[@]}"; do
  [[ "$(cat "$NEWHOME/$path")" == "$path" ]] || die "upgrade changed personal $path"
done
# A retired name must not delete through a link or match a directory.
mv "$NEWHOME/.config/ghostty/themes" "$WORK/linked-themes"
ln -s "$WORK/linked-themes" "$NEWHOME/.config/ghostty/themes"
mkdir "$NEWHOME/.pi/agent/themes/dotfiles-dark.json"
printf '%s\n' 'leave alone' > "$WORK/linked-themes/dotfiles-light"
printf '%s\n' 'leave alone' > "$NEWHOME/.pi/agent/themes/dotfiles-dark.json/personal"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
[[ -L "$NEWHOME/.config/ghostty/themes" ]] || die "upgrade replaced linked theme directory"
grep -Fxq 'leave alone' "$WORK/linked-themes/dotfiles-light" || die "upgrade removed a linked theme"
grep -Fxq 'leave alone' "$NEWHOME/.pi/agent/themes/dotfiles-dark.json/personal" \
  || die "upgrade removed a directory at a retired name"
ok "appearance settings verified; old theme files removed without touching personal themes"

step "Pi extensions and local executable PATH"
# pi extensions: installed, and their unit harnesses pass (pure helpers +
# lifecycle against a fake pi; provider-usage through pi's own status
# sanitizer, title-screen through a fake Theme with receiver mechanics).
[[ -f "$NEWHOME/.pi/agent/extensions/provider-usage.ts" ]] \
  || die "provider-usage.ts missing from ~/.pi/agent/extensions"
node "$SOURCE/scripts/test-provider-usage.mjs" \
  || die "provider-usage unit harness failed"
[[ -f "$NEWHOME/.pi/agent/extensions/title-screen.ts" ]] \
  || die "title-screen.ts missing from ~/.pi/agent/extensions"
node "$SOURCE/scripts/test-title-screen.mjs" \
  || die "title-screen unit harness failed"
out="$(fresh_zsh '[[ $path[(r)$HOME/.local/bin] ]] && echo lbin=yes')"
[[ "$out" == *lbin=yes* ]] || die "login PATH does not include ~/.local/bin"
step "fresh login shell (new terminal window)"
out="$(fresh_zsh '
  echo "hist=$HISTFILE"
  echo "plen=${#PROMPT}"
  echo "zdot=${ZDOTDIR:-}"
  echo "share=$( [[ -o sharehistory ]] && echo yes || echo no )"
  echo "alias=$(alias ll >/dev/null 2>&1 && echo yes || echo no)"
' || true)"
[[ "$out" == *"hist=$NEWHOME/.zsh_history"* ]] || die "HISTFILE not the shared one: $out"
[[ "$out" == *"zdot="$'\n'* ]] || [[ "$out" == *"zdot=
"* ]] || die "ZDOTDIR should be unset: $out"
plen="$(sed -n 's/^plen=//p' <<<"$out")"
(( plen > 50 )) || die "PROMPT looks like a default prompt (len $plen)"
[[ "$out" == *"share=yes"* ]] || die "SHARE_HISTORY not on"
[[ "$out" == *"alias=yes"* ]] || die "aliases missing"
[[ -f "$NEWHOME/.zcompdump" ]] || die "compinit did not run"
ok "prompt, shared history, options, aliases, completion"

step "EDITOR and VISUAL: ttt with its launcher, vim otherwise"
# The shell sources this optional user file after adding Homebrew to PATH
# but before choosing an editor. Shadow the host PATH in the scratch home.
editor_bin="$WORK/editor-bin"
mkdir -p "$editor_bin"
printf '#!/bin/sh\nexit 99\n' > "$editor_bin/nvim"
chmod +x "$editor_bin/nvim"
printf 'export PATH="%s:/usr/bin:/bin:/usr/sbin:/sbin"\n' "$editor_bin" \
  > "$NEWHOME/.local/bin/env"
chmod +x "$NEWHOME/.local/bin/env"
[[ "$(fresh_zsh 'print -r -- "$EDITOR/$VISUAL"')" == vim/vim ]] \
  || die "without ttt both variables should fall back to Vim, even with nvim installed"
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$editor_bin/ttt"
chmod +x "$editor_bin/ttt"
mv "$NEWHOME/.local/bin/ttt-editor" "$WORK/ttt-editor"
[[ "$(fresh_zsh 'print -r -- "$EDITOR/$VISUAL"')" == vim/vim ]] \
  || die "with ttt but no launcher (e.g. after applying only .zshrc), both variables should fall back to Vim"
mv "$WORK/ttt-editor" "$NEWHOME/.local/bin/ttt-editor"
[[ "$(fresh_zsh 'print -r -- "$EDITOR/$VISUAL"')" == ttt-editor/ttt-editor ]] \
  || die "with ttt and its launcher both editor variables must name the launcher"
# env looks up the editor as one executable, without shell splitting.
[[ "$(fresh_zsh 'env "$VISUAL" "file with spaces"')" == $'--new-window\nfile with spaces' ]] \
  || die 'the launcher must bypass window reuse and pass the filename unchanged'
rm "$NEWHOME/.local/bin/env"
ok "EDITOR and VISUAL select blocking ttt or fall back to Vim"

step "shell integrations: guarded, after compinit, syntax highlighting last"
# The three quality-of-life blocks (fzf keybindings, autosuggestions,
# syntax highlighting) are guarded by file existence: an environment
# without the brew formulas -- CI, a fresh install mid-setup -- takes the
# absent branch and stays quiet, which is exactly what this run exercises
# functionally. What every environment CAN check is shape: all three
# source lines render, they sit after compinit, ghost text is indexed
# color 8 (never a hex), and zsh-syntax-highlighting is the final source
# in the file (it wraps ZLE widgets at load; a later binding would wrap
# a stale copy).
zrc="$NEWHOME/.zshrc"
compinit_line="$(grep -nE '^[[:space:]]*compinit ' "$zrc" | cut -d: -f1 | head -1 || true)"
fzf_line="$(grep -nF '$HOMEBREW_PREFIX/opt/fzf/shell/key-bindings.zsh' "$zrc" | cut -d: -f1 | head -1 || true)"
asugg_line="$(grep -nF '$HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh' "$zrc" | cut -d: -f1 | head -1 || true)"
zshy_line="$(grep -nF '$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh' "$zrc" | cut -d: -f1 | head -1 || true)"
[[ -n "$compinit_line" ]] || die "~/.zshrc: compinit invocation not found"
for pair in "fzf:$fzf_line" "autosuggestions:$asugg_line" "syntax-highlighting:$zshy_line"; do
  name="${pair%%:*}"; line="${pair##*:}"
  [[ -n "$line" ]] || die "~/.zshrc: $name integration source line missing"
  (( line > compinit_line )) \
    || die "~/.zshrc: $name must source after compinit (line $line <= $compinit_line)"
done
grep -qF "ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'" "$zrc" \
  || die "~/.zshrc: ghost text must be indexed color 8, not a hex"
last_source="$(grep -E '^[^#]*[[:space:]]source [^[:space:]]' "$zrc" | tail -1 || true)"
[[ "$last_source" == *zsh-syntax-highlighting* ]] \
  || die "~/.zshrc: zsh-syntax-highlighting must be the last source (got: $last_source)"
ok "all three render after compinit; ghost text indexed; highlighting last"

step "suggestion keys: ctrl+enter runs, ctrl+option+enter accepts; else stock"
# Ghostty encodes the ctrl-modified Enters in modifyOtherKeys CSI form
# (esc[27;N;13~, N = 1 + ctrl 4 + alt 2); tmux's extended-keys csi-u
# forwarding re-encodes the same chords as esc[13;Nu for panes, so both
# byte forms are bound to the same widgets. ctrl+enter runs the
# suggestion as-is, ctrl+option+enter accepts without running -- and
# everything else keeps its stock binding, asserted directly
# (option+enter stays the stock self-insert-unmeta fallback, ctrl-w
# kills a word, ctrl-b moves a char, ctrl-l clears). Option+forward-
# delete (and its esc-prefix twin) kills the next word; plain forward-
# delete kills a char. The suggestion keys only exist where the formula
# does: rendered binds are asserted always, live bindings only where
# the plugin is installed.
out="$(fresh_zsh 'bindkey "^W"; bindkey "^B"; bindkey "^L"; bindkey "^[^M"; bindkey "^[[27;5;13~"; bindkey "^[[13;5u"; bindkey "^[[27;7;13~"; bindkey "^[[13;7u"; bindkey "^[[3;3~"; bindkey "^[^[[3~"; bindkey "^[[3~"; [[ ${+widgets[autosuggest-accept]} == 1 ]] && print plugin=yes || print plugin=no; (( ${+functions[_zsh_autosuggest_start]} )) && _zsh_autosuggest_start; print "w=${widgets[run-suggestion]:-none}"' || true)"
[[ "$out" == *'"^W" backward-kill-word'* ]] || die "~/.zshrc: ctrl-w must keep the stock backward-kill-word"
[[ "$out" == *'"^B" backward-char'* ]] || die "~/.zshrc: ctrl-b must keep the stock backward-char"
[[ "$out" == *'"^L" clear-screen'* ]] || die "~/.zshrc: ctrl-l must keep the stock clear-screen"
[[ "$out" == *'"^[^M" self-insert-unmeta'* ]] || die "~/.zshrc: option+enter must keep the stock binding"
[[ "$out" == *'"^[[3;3~" kill-word'* ]] || die "~/.zshrc: option+forward-delete must kill the next word"
[[ "$out" == *'"^[^[[3~" kill-word'* ]] || die "~/.zshrc: esc-prefix option+forward-delete must kill the next word"
[[ "$out" == *'"^[[3~" delete-char'* ]] || die "~/.zshrc: forward-delete must delete one char"
grep -qF "bindkey '^[[27;5;13~' run-suggestion" "$zrc" \
  || die "~/.zshrc: ctrl+enter must run the suggestion as-is"
grep -qF "bindkey '^[[13;5u' run-suggestion" "$zrc" \
  || die "~/.zshrc: the csi-u twin must run the suggestion as-is (tmux forwarding)"
grep -qF "bindkey '^[[27;7;13~' autosuggest-accept" "$zrc" \
  || die "~/.zshrc: ctrl+option+enter must accept the suggestion"
grep -qF "bindkey '^[[13;7u' autosuggest-accept" "$zrc" \
  || die "~/.zshrc: the csi-u twin must accept the suggestion (tmux forwarding)"
grep -qF "ZSH_AUTOSUGGEST_IGNORE_WIDGETS+='run-suggestion'" "$zrc" \
  || die "~/.zshrc: run-suggestion must be exempted from the plugin's modify-wrapping (which clears POSTDISPLAY before the body runs)"
if [[ "$out" == *plugin=yes* ]]; then
  [[ "$out" == *'"^[[27;5;13~" run-suggestion'* ]] \
    || die "~/.zshrc: ctrl+enter must run the suggestion as-is (live)"
  [[ "$out" == *'"^[[13;5u" run-suggestion'* ]] \
    || die "~/.zshrc: the csi-u twin must run the suggestion as-is (live)"
  [[ "$out" == *'"^[[27;7;13~" autosuggest-accept'* ]] \
    || die "~/.zshrc: ctrl+option+enter must accept the suggestion (live)"
  [[ "$out" == *'"^[[13;7u" autosuggest-accept'* ]] \
    || die "~/.zshrc: the csi-u twin must accept the suggestion (live)"
  [[ "$out" == *'w=user:run-suggestion'* ]] \
    || die "~/.zshrc: run-suggestion must survive the plugin's rebinder unwrapped (w=${out##*w=})"
  ok "stock defaults preserved; ctrl+enter runs, ctrl+option+enter accepts, unwrapped via IGNORE_WIDGETS"
else
  ok "absent-formula branch: binds render, defaults stock, live bindings skipped"
fi

step "legacy ZDOTDIR guard (pre-unification Ghostty window)"
# A Ghostty still running from before the unification exports ZDOTDIR at
# the legacy directory for every window it opens; the guard must repair it.
out="$(env -i HOME="$NEWHOME" TERM=xterm-256color \
      PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
      ZDOTDIR="$NEWHOME/.config/zsh-ghostty" \
      /bin/zsh -l -i -c '
        echo "zdot=${ZDOTDIR:-}"
        echo "hist=$HISTFILE"
        echo "plen=${#PROMPT}"
      ' 2>/dev/null || true)"
[[ "$out" == *"zdot="$'\n'* || "$out" == *"zdot=
"* ]] || die "guard did not unset ZDOTDIR: $out"
[[ "$out" == *"hist=$NEWHOME/.zsh_history"* ]] || die "guarded shell has wrong HISTFILE: $out"
plen="$(sed -n 's/^plen=//p' <<<"$out")"
(( plen > 50 )) || die "guarded shell fell back to default prompt"
ok "stale ZDOTDIR is redirected to the real config"

step "SSH session prompt"
out="$(env -i HOME="$NEWHOME" TERM=xterm-256color \
      PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
      SSH_CONNECTION="203.0.113.9 51234 192.168.4.32 22" \
      /bin/zsh -l -i -c 'print -P "$PROMPT" | grep -q "@" && echo seg=yes' \
      2>/dev/null || true)"
[[ "$out" == *"seg=yes"* ]] || die "SSH prompt lacks user@host segment"
ok "user@host segment present over SSH"

step "prompt git-state glyphs keep their spacing"
# The staged/unstaged markers carry their own leading space (issue #5): they
# must never render touching each other or the branch name, and a clean tree
# must carry neither glyph nor a stray gap. Branch name is irrelevant to the
# assertions, so CI's git default (master) is fine. Shape-checked too: every
# icon-to-text boundary in ps1.zsh carries a space -- wide-ink nerd-font
# glyphs otherwise overpaint the character that follows (seen over SSH).
for pat in '${GB_SERVER_ICON} %n' '${GB_GIT_ICON} %b' '${GB_GEAR_ICON} %j' \
           '${GB_HOURGLASS_ICON} $(printf'; do
  grep -qF "$pat" "$NEWHOME/.config/zsh/ps1.zsh" \
    || die "ps1.zsh: icon/text boundary lost its space: $pat"
done
grepo="$WORK/grepo"
git init -q "$grepo"
git -C "$grepo" -c user.email=smoke@t -c user.name=smoke commit -q --allow-empty -m x
run_vcs() { (cd "$grepo" && zsh -c '
  source "'$NEWHOME'"/.config/zsh/ps1.zsh
  vcs_info; print -r -- "$vcs_info_msg_0_"'); }
msg="$(run_vcs)"
[[ "$msg" == *" ○"* || "$msg" == *" ●"* ]] && die "clean tree shows markers: $msg"
echo x >"$grepo/f" && git -C "$grepo" add f
msg="$(run_vcs)"
[[ "$msg" == *" ●"* && "$msg" != *"○"* ]] || die "staged-only state wrong: $msg"
echo y >>"$grepo/f"
msg="$(run_vcs)"
[[ "$msg" == *" ○"* && "$msg" == *" ●"* ]] || die "markers lost their gap: $msg"
ok "glyphs separated; clean tree clean"

step "history shared across separate shells"
TOKEN="smoke-$(date +%s)-$RANDOM"
fresh_zsh "print -S '$TOKEN'" >/dev/null 2>&1 || true
[[ -f "$NEWHOME/.zsh_history" ]] || die "first shell did not write HISTFILE"
# Drive the second shell from stdin, not -c: SHARE_HISTORY imports the file
# at each command-line read, which a -c one-shot never reaches -- a real
# terminal session does, so that is what we emulate here.
out="$(printf 'fc -l | grep -q %s && echo found=yes\nexit\n' "$TOKEN" \
      | env -i HOME="$NEWHOME" TERM=xterm-256color \
          PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
          /bin/zsh -l -i 2>/dev/null || true)"
[[ "$out" == *found=yes* ]] || die "history not shared between shells"
ok "written in one shell, visible in the next"

step "clipboard helpers: clipcopy/clippaste round-trip"
# The oh-my-zsh clipboard pair, reimplemented in ~/.zshrc against
# pbcopy/pbpaste (stock macOS -- the repo's one platform). Hermetic the
# same way the delta and tmux cases are: fake pbcopy/pbpaste capture to
# a file, so running the suite never clobbers the developer's real
# clipboard. Comparisons against that file are byte-exact (cmp) -- a
# $( )-stripped string compare cannot see a lost or extra trailing
# newline. PATH is re-asserted INSIDE the payload because the login
# shell's path_helper rebuilds PATH from /etc/paths and would otherwise
# bury the shims behind the real /usr/bin/pbcopy (wrap_zsh re-sets PATH
# for the same reason). The bare-invocation case uses an explicit
# </dev/null redirect instead of the pty harness: with the -p /dev/stdin
# pipe check, a tty and /dev/null take the IDENTICAL else branch (both
# fail -p), so the redirect pins the branch deterministically -- and a
# regressed ! -t 0 check would copy the empty stream, return 0, and
# trip fail=bare-rc. The directory case is a message assert, not just
# rc: pbcopy < dir aborts with an ObjC stack trace (the shim's cat
# merely errors "Is a directory"), so only the function's own clean
# message proves the -d precheck fired.
cbin="$WORK/cbin"; FAKEPB="$WORK/fake-pasteboard"
mkdir -p "$cbin"
printf '#!/bin/sh\ncat > "$FAKE_PB"\n' > "$cbin/pbcopy"
printf '#!/bin/sh\ncat "$FAKE_PB"\n'  > "$cbin/pbpaste"
chmod +x "$cbin/pbcopy" "$cbin/pbpaste"
printf 'file-token\n' > "$WORK/clip-file"
printf 'pipe-token\n' > "$WORK/expect-pipe"
out="$(env -i HOME="$NEWHOME" TERM=xterm-256color \
      PATH="$cbin:/usr/bin:/bin" FAKE_PB="$FAKEPB" CBIN="$cbin" \
      CLIPFILE="$WORK/clip-file" EXPECTPIPE="$WORK/expect-pipe" \
      WORKDIR="$WORK" \
      /bin/zsh -l -i -c '
  PATH="$CBIN:/usr/bin:/bin"
  print -r -- pipe-token | clipcopy || { echo fail=pipe-copy; exit 1; }
  cmp -s "$FAKE_PB" "$EXPECTPIPE" || { echo fail=pipe-bytes; exit 1; }
  [[ "$(clippaste)" == pipe-token ]] || { echo fail=pipe-paste; exit 1; }
  clipcopy "$CLIPFILE" || { echo fail=file-copy; exit 1; }
  cmp -s "$FAKE_PB" "$CLIPFILE" || { echo fail=file-bytes; exit 1; }
  clipcopy "$WORKDIR/no-such-clip" && { echo fail=missing-rc; exit 1; }
  clipcopy "$WORKDIR" && { echo fail=dir-rc; exit 1; }
  clipcopy "$CLIPFILE" "$CLIPFILE" && { echo fail=multi-rc; exit 1; }
  clipcopy </dev/null && { echo fail=bare-rc; exit 1; }
  clipcopy --help || { echo fail=help-rc; exit 1; }
  echo round-trip=yes
' 2>&1 || true)"
[[ "$out" == *round-trip=yes* ]] || die "clipcopy/clippaste: $out"
for want in 'clipcopy: not readable: ' 'clipcopy: is a directory: ' \
            'clipcopy: one file at a time' 'usage: <command> | clipcopy'; do
  grep -qF "$want" <<<"$out" \
    || die "clipcopy/clippaste: message missing: $want -- $out"
done
ok "byte-exact pipe + file round-trip; bare/dir/multi/missing/help all behave"

step "one blank line before each prompt after output"
# Locks in the fix for #4 plus the clear/Ctrl-L refinement. Drive a real
# interactive shell over stdin with an isolated ZDOTDIR whose .zshrc only
# sources the applied ps1.zsh: two commands must each be followed by exactly
# one blank line (2 total), Enter-only prompts add none, the session must not
# open with one, and `clear` must not leave one at the top of the cleared
# screen. Output is captured to a file (command substitution would strip the
# trailing blank) and ANSI escapes are stripped before counting -- they are
# invisible in a terminal but would otherwise mask the clear blank-line bug,
# because `clear` emits no trailing newline for the prompt's print to occupy.
zdot="$WORK/zdot"; mkdir -p "$zdot"
printf '%s\n' "source $NEWHOME/.config/zsh/ps1.zsh" > "$zdot/.zshrc"
printf 'echo one\nclear\n\n\necho two\nexit\n' \
  | env -i HOME="$NEWHOME" ZDOTDIR="$zdot" TERM=xterm-256color \
      PATH="/usr/bin:/bin" /bin/zsh -i > "$WORK/prompt-out" 2>/dev/null || true
LC_ALL=C sed $'s/\x1b\[[0-9;]*[A-Za-z]//g' "$WORK/prompt-out" > "$WORK/prompt-visual"
out="$(cat "$WORK/prompt-visual")"
[[ "$(sed -n 1p "$WORK/prompt-visual")" == one ]] || die "session opens with a blank line: $out"
blanks="$(grep -c '^$' "$WORK/prompt-visual")"
(( blanks == 2 )) || die "want exactly 2 blank lines (one per command, none after clear), got $blanks: $out"
ok "2 commands -> 2 blank lines; clear and empty prompts add none"

step "pi launches directly and protects the Homebrew binary"
wbin="$WORK/pi-bin"; proj="$WORK/demoproj"; mkdir -p "$wbin" "$proj"
TLOG="$WORK/pi-tmux.log"; PLOG="$WORK/pi-args.log"
cat > "$wbin/tmux" <<'SH'
#!/bin/sh
: > "$FAKE_TMUX"
exit 99
SH
cat > "$wbin/pi" <<'SH'
#!/bin/sh
printf '<%s>\n' "$@" >> "$FAKE_PI"
SH
chmod +x "$wbin/tmux" "$wbin/pi"
run_pi() {
  env -i HOME="$NEWHOME" TERM=xterm-256color SHELL=/bin/zsh \
      PATH="$wbin:/usr/bin:/bin" FAKE_TMUX="$TLOG" FAKE_PI="$PLOG" PI_TMUX_WRAP=force \
      /bin/zsh -l -i -c "PATH='$wbin:/usr/bin:/bin'; cd '$proj' && pi $1" 2>&1
}
out="$(run_pi "-n 'Auth Refactor'")" || die "direct pi launch failed: $out"
[[ "$(cat "$PLOG")" == $'<-n>\n<Auth Refactor>' ]] \
  || die "pi must forward the topic unchanged without adding theme flags"

# Explicit package/model targets pass through; binary updates are refused.
: > "$PLOG"
rc=0; out="$(run_pi update)" || rc=$?
(( rc != 0 )) || die "bare pi update must be refused"
[[ "$out" == *'brew upgrade pi-coding-agent'* ]] \
  || die "update refusal must name the brew path: $out"
[[ ! -s "$PLOG" ]] || die "refused pi update must not run pi"
for u in "--self" "--force" "--all" "--approve" "--no-approve" \
         "self" "pi" "--extensions self" "--extensions pi" \
         "--approve npm:@x/y" \
         "-a" "-na" "''" "-x" "--extension self" "--extension"; do
  : > "$PLOG"
  run_pi "update $u" >/dev/null \
    && die "pi update $u must be refused"
  [[ ! -s "$PLOG" ]] || die "pi update $u must not run pi"
done
for u in "--extensions" "--models" "npm:@gotgenes/pi-permission-system" \
         "--extension npm:@foo/bar"; do
  : > "$PLOG"
  run_pi "update $u" >/dev/null \
    || die "package-only pi update $u must pass through"
  [[ "$(cat "$PLOG")" == "$(printf '<%s>\n' update $u)" ]] \
    || die "pi update $u must reach pi verbatim: $(cat "$PLOG")"
done
[[ ! -e "$TLOG" ]] || die "pi must not invoke tmux"
ok "direct launch preserves arguments; binary updates refused, targeted updates pass"

step "Herdr desktop: telemetry, word-editing keys, migration boundaries"
[[ ! -e "$NEWHOME/.config/herdr/config.toml" ]] || die "legacy TUI config installed"
[[ ! -e "$NEWHOME/.pi/agent/extensions/herdr-agent-state.ts" ]] \
  || die "legacy TUI integration installed"
fresh_zsh '(( ! ${+functions[herdr]} ))' >/dev/null \
  || die "legacy herdr shell wrapper still defined"
python3 "$SOURCE/scripts/test-herdr-setup.py" "$NEWHOME" \
  || die "desktop Herdr setup harness failed"
ok "desktop cask, telemetry off, Paper/Ink theme pair, word keys match Pi;
    upgrade preserves unrelated keys/runtime data; imports exclude app/core state"

step "chezmoi-runbook skill: project-local, linked to the live runbook"
SKILL="$SOURCE/.agents/skills/chezmoi-runbook/SKILL.md"
RUNBOOK_TARGET="$NEWHOME/.pi/agent/skills/chezmoi-runbook"
[[ -f "$SKILL" ]] || die "project-local chezmoi-runbook skill missing"
[[ ! -e "$RUNBOOK_TARGET" ]] || die "runbook installed globally on a fresh apply"
[[ ! -e "$NEWHOME/.agents/skills/chezmoi-runbook" ]] || die "repo-local runbook installed to HOME"
if ! python3 - "$SKILL" "$SOURCE" <<'PY'
from pathlib import Path
import re, sys
skill = Path(sys.argv[1])
source = Path(sys.argv[2])
text = skill.read_text()
m = re.match(r"---\n(.*?\n)---\n", text, re.S)
assert m, "frontmatter block (--- ... ---) missing or never closed"
fm = m.group(1)
name = re.search(r"^name: (.+)$", fm, re.M)
desc = re.search(r"^description: (.+)$", fm, re.M)
assert name and name.group(1) == skill.parent.name == "chezmoi-runbook"
assert re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name.group(1)) \
    and len(name.group(1)) <= 64, f"frontmatter: bad name {name.group(1)!r}"
assert desc and desc.group(1).strip(), "frontmatter: description missing/empty"
assert len(desc.group(1)) <= 1024, "frontmatter: description over 1024 chars"
assert "```" not in text, "keep commands in AGENTS.md, not the entry-point skill"
links = re.findall(r"\[[^\]]+\]\(([^)]+)\)", text)
required = {
    "../../../AGENTS.md",
    "../../../AGENTS.md#verifying-a-change",
    "../../../docs/developing.md",
}
assert required <= set(links), "skill lost a required runbook link"
for link in links:
    path, _, anchor = link.partition("#")
    target = (skill.parent / path).resolve()
    assert target.is_relative_to(source.resolve()), f"link escapes repo: {link}"
    assert target.is_file(), f"broken skill link: {link}"
    if anchor:
        headings = re.findall(r"^#+ (.+)$", target.read_text(), re.M)
        anchors = {re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-") for h in headings}
        assert anchor in anchors, f"missing runbook heading: {link}"
PY
then die "local skill frontmatter or links invalid (see python output above)"
fi
grep -q '^scripts/smoke-test.sh' "$SOURCE/AGENTS.md" \
  || die "AGENTS.md lost the smoke-test command the runbook links to"
HOME="$NEWHOME" node "$SOURCE/scripts/test-project-skills.mjs" "$SOURCE" "$NEWHOME" \
  || die "project skill discovery harness failed"
ok "local frontmatter + runbook links valid; runbook never installed to HOME"

step "former global skills: fresh install and upgrade cleanup"
REVIEW_TARGET="$NEWHOME/.pi/agent/skills/code-review-skill"
USER_SKILL="$NEWHOME/.pi/agent/skills/user-skill/SKILL.md"
[[ ! -e "$REVIEW_TARGET" ]] || die "retired skill present on fresh install"
mkdir -p "$NEWHOME/.agents"
cp -R "$NEWHOME/.agents" "$WORK/agents-before-retirement"
mkdir -p "$REVIEW_TARGET/reference" "$RUNBOOK_TARGET" "$(dirname "$USER_SKILL")" \
  "$NEWHOME/.pi/agent/skills/grilling" "$NEWHOME/.pi/agent/skills/grill-me"
printf 'old interview\n' > "$NEWHOME/.pi/agent/skills/grilling/SKILL.md"
printf 'old wrapper\n' > "$NEWHOME/.pi/agent/skills/grill-me/SKILL.md"
printf 'old skill\n' > "$REVIEW_TARGET/SKILL.md"
printf 'old resource\n' > "$REVIEW_TARGET/reference/guide.md"
printf 'old global runbook\n' > "$RUNBOOK_TARGET/SKILL.md"
printf 'user-owned skill\n' > "$USER_SKILL"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
[[ ! -e "$REVIEW_TARGET" ]] || die "apply did not remove the retired skill"
grep -qxF 'user-owned skill' "$USER_SKILL" \
  || die "apply changed an unrelated user skill"
[[ ! -e "$RUNBOOK_TARGET" ]] || die "apply did not remove the global runbook"
[[ -f "$SKILL" ]] || die "apply removed the project-local runbook"
[[ ! -e "$NEWHOME/.agents/skills/chezmoi-runbook" ]] || die "apply installed the project-local runbook"
for name in grilling grill-me; do
  [[ ! -e "$NEWHOME/.pi/agent/skills/$name" ]] || die "old chezmoi $name copy survived"
done
diff -qr "$WORK/agents-before-retirement" "$NEWHOME/.agents" \
  || die "retiring legacy skills changed unrelated .agents content"
[[ -z "$(chezmoi --source "$SOURCE" --destination "$NEWHOME" diff --exclude=scripts)" ]] \
  || die "chezmoi file diff is not empty after skill cleanup"
ok "former global skills removed; local runbook and unrelated user skills preserved"

step "retired package-update extension: fresh install and upgrade cleanup"
UPDATE_TARGET="$NEWHOME/.pi/agent/extensions/package-update-prompt.ts"
USER_EXTENSION="$NEWHOME/.pi/agent/extensions/user-extension.ts"
[[ ! -e "$UPDATE_TARGET" ]] || die "retired extension present on fresh install"
printf 'old extension\n' > "$UPDATE_TARGET"
printf 'user-owned extension\n' > "$USER_EXTENSION"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
[[ ! -e "$UPDATE_TARGET" ]] || die "apply did not remove the retired extension"
grep -qxF 'user-owned extension' "$USER_EXTENSION" \
  || die "apply changed an unrelated user extension"
for extension in provider-usage title-screen; do
  [[ -f "$NEWHOME/.pi/agent/extensions/$extension.ts" ]] \
    || die "apply removed the $extension extension"
done
[[ -z "$(chezmoi --source "$SOURCE" --destination "$NEWHOME" diff --exclude=scripts)" ]] \
  || die "chezmoi file diff is not empty after extension cleanup"
ok "retired extension removed; managed and unrelated user extensions preserved"

step "Pi permission policy"
# Exercise credential rules using both the symlinked HOME and its physical path.
PERMISSIONS_HOME="$(cd "$WORK" && pwd -P)/home-alias"
ln -s "$NEWHOME" "$PERMISSIONS_HOME"
env -i HOME="$PERMISSIONS_HOME" PATH="$PATH" TMPDIR="$WORK" \
  PI_CODING_AGENT_DIR="$PERMISSIONS_HOME/.pi/agent" ${PI_PACKAGE_DIR:+"PI_PACKAGE_DIR=$PI_PACKAGE_DIR"} \
  node "$SOURCE/scripts/test-pi-permissions.mjs" "$PERMISSIONS_HOME" \
  "${PI_PERMISSION_EXTENSION_DIR:-${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/npm/node_modules/@gotgenes/pi-permission-system}" \
  || die "Pi permission policy harness failed"

printf '\nALL PASS\n'
