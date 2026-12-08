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
#   9. the light/dark mode wiring: ghostty's theme line (pair when
#      theme = "system", single when pinned), and the delta-theme
#      wrapper (exercised with fake `defaults`/`delta` shims,
#      so no GUI toggling is required)
#  10. the color system: the chosen theme names resolve from the
#      vendored mirror in themes/ (via the same script the templates
#      call), no rendered output carries a hex the themes don't define,
#      and pi's themes ride the viewing terminal's indexed slots
#      (bg/fg/accents/grey on 0-15 and defaults, shades on the fixed
#      xterm cube) so SSH'd pi
#      follows the terminal you are looking at -- only the two tool
#      tints remain live hexes
#  11. the tmux config renders with pi's requirements intact: extended
#      keys (Shift+Enter survives the tmux layer), OSC 52 clipboard,
#      truecolor passthrough, mouse-wheel copy-mode scrollback, status-bar
#      window separator — file-shape only; no tmux binary needed
#  12. the pi wrapper: `pi` always CREATES a session (never attaches —
#      rejoining is manual `tmux attach`), names it after the project dir
#      (-2/-3 on collision) or the sanitized -n topic, passes
#      --use-theme dotfiles-{light,dark} decided from the VIEWING terminal
#      (pi cannot ask through the tmux layer; non-tty runs fall back dark),
#      keeps tmux wrapping for a user-supplied --use-theme (only the
#      injection is suppressed), and falls through to plain pi inside
#      tmux / inside Herdr (HC_TERMINAL_ID: core owns persistence) /
#      without the binary / from $HOME / for one-shot -p runs — exercised
#      with fake tmux+pi shims, including desktop/core under force-wrap
#  12b. desktop Herdr: app cask + resolver-generated palettes; system/light/
#      dark appearance, sparse/custom theme regeneration, legacy retirement,
#      runtime preservation and import boundaries (no app/core needed)
#  13. the tmux_wrap setting: "on" (the committed value) renders no env
#      default and leaves PI_TMUX_WRAP unset; "off" renders
#      : ${PI_TMUX_WRAP:=never} into ~/.zshrc (second apply against a
#      flipped settings file via DOTFILES_SETTINGS_FILE, the same override
#      pattern as the themes dir); an invalid value fails the resolver
#  14. the shell integrations' shape: fzf + autosuggestions + syntax
#      highlighting blocks render after compinit, ghost text uses indexed
#      color 8 (no hex), and zsh-syntax-highlighting is the LAST source in
#      ~/.zshrc -- the absent-formula branch is what CI exercises live
#  15. sparse custom themes: a palette slot the theme never set defaults
#      to the background -- pi must emit the role's hex, not ride the slot
#      index (which could show an unrelated color in the viewing terminal)
#  16. a pinned theme mode (theme = "dark"): PI_THEME_PINNED renders into
#      ~/.zshrc, pi's settings.json carries the single theme, and the
#      wrapper wraps WITHOUT --use-theme (the flag beats settings.json
#      and would silently override the pin)
#  17. the theme probe itself, on a real pty: the 997;1/2 mapping, the
#      gamma-corrected luminance threshold (mid-tones classify opposite
#      to a naive average), every OSC 11 reply shape pi's parser accepts,
#      typeahead preservation, and the silent-terminal dark fallback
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
#      select an ANSI theme without changing other preferences or replacing links;
#      retire only shipped Neovim files, not user config or runtime
#
#  22. the former global runbook, retired code review skill and update extension:
#      absent on fresh installs; apply removes old installed copies without
#      touching unrelated user skills or extensions
#
#  23. local skill selection: apply reconciles checkout-owned auto-discovery
#      symlinks; selection changes, live edits, empty lists, migration, ownership
#      and invalid/missing inputs are tested without copies or package installers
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

# A new machine must supply its own local skills checkout. Use a tiny fixture,
# never the developer's checkout. Reject public Git and package install calls.
mkdir -p "$WORK/bin"
REAL_GIT="$(command -v git)"
printf '#!/bin/sh\nfor arg; do\ncase "$arg" in http://*|https://*|git://*|ssh://*|git@*) echo "unexpected network Git invocation" >&2; exit 99;; esac\ndone\nexec "%s" "$@"\n' "$REAL_GIT" > "$WORK/bin/git"
printf '#!/bin/sh\necho "unexpected npx invocation" >&2\nexit 99\n' > "$WORK/bin/npx"
chmod +x "$WORK/bin/git" "$WORK/bin/npx"
export PATH="$WORK/bin:$PATH"
python3 - "$NEWHOME" <<'PY'
import json, sys
from pathlib import Path
repo = Path(sys.argv[1]) / 'gh/skills'
paths = ['skills/engineering/implement', 'skills/engineering/code-review', 'skills/productivity/grill-me']
for path in paths + ['skills/in-progress/not-selected']:
    directory = repo / path
    directory.mkdir(parents=True)
    name = directory.name
    explicit = 'disable-model-invocation: true\n' if name == 'grill-me' else ''
    (directory / 'SKILL.md').write_text(f'---\nname: {name}\ndescription: Offline {name} fixture.\n{explicit}---\n\nLocal content.\n')
(repo / 'enabled-skills.json').write_text(json.dumps(paths))
PY

step "chezmoi apply into a pristine HOME"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply
# The locally supplied checkout is an input, not an installed build artifact.
[[ -z "$(chezmoi --source "$SOURCE" --destination "$NEWHOME" diff --exclude=scripts)" ]] \
  || die "chezmoi file diff is not empty after apply"
for f in .zshrc .zprofile .config/zsh/ps1.zsh \
         .config/zsh-ghostty/.zshenv .config/ghostty/config \
         .config/ghostty/themes/dotfiles-light \
         .config/ghostty/themes/dotfiles-dark \
         .config/herdr-app/settings.json \
         .config/herdr-app/themes/dotfiles-light.json \
         .config/herdr-app/themes/dotfiles-dark.json \
         .config/ttt/settings.json .config/ttt/themes/dotfiles.json \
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

step "editor migration: ttt theme selection and exact retirement on upgrade"
grep -qx 'tap "eugenioenko/ttt"' "$SOURCE/Brewfile" \
  || die "Brewfile is missing the official ttt tap"
grep -q '^brew "eugenioenko/ttt/ttt"' "$SOURCE/Brewfile" \
  || die "Brewfile needs the fully qualified ttt formula"
if grep -Eq '^brew "(neovim|tree-sitter-cli|lua-language-server|ruff|pyright|ipython|fd)"' "$SOURCE/Brewfile"; then
  die "Brewfile still declares a dependency from the retired editor stack"
fi
[[ ! -e "$NEWHOME/.config/nvim" ]] || die "fresh apply installed Neovim config"
TTT_SETTINGS="$NEWHOME/.config/ttt/settings.json"
python3 - "$TTT_SETTINGS" <<'PY'
import json, sys
from pathlib import Path
settings = Path(sys.argv[1])
assert json.loads(settings.read_text()) == {'theme': 'dotfiles'}, 'fresh ttt settings must only select the theme'
theme = json.loads((settings.parent / 'themes/dotfiles.json').read_text())
assert theme['default'] == {'fg': '', 'bg': ''}, 'ttt must use the viewing terminal defaults'
ansi = {'', 'default', 'black', 'maroon', 'green', 'olive', 'navy', 'purple', 'teal',
        'silver', 'gray', 'red', 'lime', 'yellow', 'blue', 'fuchsia', 'aqua', 'white'}
def check_colors(styles):
    for key, value in styles.items():
        if key in {'fg', 'bg'}:
            assert value in ansi, f'ttt color {value!r} is not a terminal palette slot'
        elif isinstance(value, dict):
            check_colors(value)
check_colors(theme)
PY
legacy_editor_files=(.config/nvim/init.lua .config/nvim/lazy-lock.json
  .config/nvim/docs/keymaps.md .config/nvim/lua/bruce/core/theming.lua)
kept_editor_files=(.config/ttt/keybindings.json .config/ttt/themes/personal.json
  .config/ttt/state.json .config/nvim/lua/bruce/core/user.lua
  .local/share/nvim/lazy/user-plugin .local/state/nvim/user-state .cache/nvim/user-cache)
for path in "${legacy_editor_files[@]}" "${kept_editor_files[@]}"; do
  mkdir -p "$(dirname "$NEWHOME/$path")"
  printf '%s\n' "$path" > "$NEWHOME/$path"
done
printf '%s\n' '{"theme":"default-light","editor":{"tabSize":2},"extra":[true,null,9007199254740993,1.234567890123456789]}' > "$WORK/ttt-before.json"
cp "$WORK/ttt-before.json" "$TTT_SETTINGS"
chezmoi --source "$SOURCE" --destination "$NEWHOME" --dry-run apply
cmp -s "$WORK/ttt-before.json" "$TTT_SETTINGS" || die "dry-run changed ttt settings"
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
python3 - "$WORK/ttt-before.json" "$TTT_SETTINGS" <<'PY'
import sys
from pathlib import Path
before, after = [Path(path).read_bytes() for path in sys.argv[1:]]
assert after == before.replace(b'"default-light"', b'"dotfiles"', 1), 'ttt apply changed more than theme selection'
PY
# Already-selected preferences are preserved even byte-for-byte, and a
# malformed file must never be replaced by a blank/default configuration.
printf '%s\n' '{ "theme" : "dotfiles", "editor": { "tabSize": 2 } }' > "$WORK/ttt-good.json"
cp "$WORK/ttt-good.json" "$TTT_SETTINGS"
chezmoi --source "$SOURCE" --destination "$NEWHOME" apply --exclude=scripts "$TTT_SETTINGS"
cmp -s "$WORK/ttt-good.json" "$TTT_SETTINGS" || die "ttt settings were needlessly rewritten"
printf '%s\n' '{ malformed' > "$WORK/ttt-bad.json"
cp "$WORK/ttt-bad.json" "$TTT_SETTINGS"
if chezmoi --source "$SOURCE" --destination "$NEWHOME" apply --exclude=scripts "$TTT_SETTINGS" > "$WORK/ttt-error" 2>&1; then
  die "ttt modifier did not reject malformed settings"
fi
cmp -s "$WORK/ttt-bad.json" "$TTT_SETTINGS" || die "ttt modifier overwrote malformed settings"
cp "$WORK/ttt-good.json" "$TTT_SETTINGS"

# A targeted apply must reject symlinks even when the hooks are skipped.
for path in .config .config/ttt .config/ttt/themes .config/ttt/settings.json; do
  mv "$NEWHOME/$path" "$WORK/ttt-linked"
  ln -s "$WORK/ttt-linked" "$NEWHOME/$path"
  if chezmoi --source "$SOURCE" --destination "$NEWHOME" apply --exclude=scripts "$NEWHOME/$path" > "$WORK/ttt-error" 2>&1; then
    die "apply did not reject symlinked $path"
  fi
  grep -Fq "$path is a symlink" "$WORK/ttt-error" || die "missing migration diagnostic for $path"
  [[ "$(readlink "$NEWHOME/$path")" == "$WORK/ttt-linked" ]] || die "apply replaced $path"
  rm "$NEWHOME/$path"
  mv "$WORK/ttt-linked" "$NEWHOME/$path"
done
cmp -s "$WORK/ttt-good.json" "$TTT_SETTINGS" || die "apply changed symlinked settings"

# add/re-add must not replace the modifier with user settings or ingest
# personal themes and editor state. Import only into a disposable source.
TTT_IMPORT="$WORK/ttt-import"
mkdir -p "$TTT_IMPORT/private_dot_config"
cp "$SOURCE/.chezmoiignore" "$TTT_IMPORT/"
cp -R "$SOURCE/private_dot_config/ttt" "$TTT_IMPORT/private_dot_config/"
ttt_import() {
  chezmoi --source "$TTT_IMPORT" --destination "$NEWHOME" \
    --persistent-state "$WORK/ttt-import.db" "$@"
}
cp "$WORK/ttt-before.json" "$TTT_SETTINGS"
ttt_import add "$NEWHOME/.config/ttt"
ttt_import add "$TTT_SETTINGS" "$NEWHOME/.config/ttt/themes/personal.json"
ttt_import re-add "$NEWHOME/.config/ttt"
diff -r "$SOURCE/private_dot_config/ttt" "$TTT_IMPORT/private_dot_config/ttt" \
  || die "ttt import changed managed source or captured user files"
cp "$WORK/ttt-good.json" "$TTT_SETTINGS"
ok "ttt inherits terminal colors; preferences and symlinks are preserved"

step "local skills: auto-discovery links and repeat apply"
python3 "$SOURCE/scripts/test-pi-skills.py"
python3 - "$SOURCE" "$NEWHOME" <<'PY'
import json, sys
from pathlib import Path
source, home = map(Path, sys.argv[1:])
repo = home / 'gh/skills'
selected = json.loads((repo / 'enabled-skills.json').read_text())
settings = json.loads((home / '.pi/agent/settings.json').read_text())
assert settings['packages'] == [
    'npm:@gotgenes/pi-permission-system', 'npm:@tintinweb/pi-subagents',
], 'managed npm package declarations drifted'
assert 'skills' not in settings, 'explicit Pi paths duplicate auto-discovery'
links = home / '.agents/skills'
assert sorted(p.name for p in links.iterdir()) == sorted(Path(p).name for p in selected)
for path in selected:
    link = links / Path(path).name
    assert link.is_symlink() and link.resolve() == (repo / path).resolve()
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
  || die "repeat apply changed settings without a manifest change"
ok "selected auto-discovery links installed; unchanged apply is offline and stable"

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

step "light-mode: the whole stack follows the appearance setting"
# theme lookup helpers: the same resolver the templates call at apply time.
# Settings come from settings.toml (the user-facing file at the repo root).
themeset() { python3 "$SOURCE/scripts/theme.py" --setting "$1"; }
themeget() { python3 "$SOURCE/scripts/theme.py" --get "$@"; }
MODE="$(themeset theme)"
LTHEME="$(themeset light_theme)"
DTHEME="$(themeset dark_theme)"
[[ "$MODE" == system || "$MODE" == light || "$MODE" == dark ]] \
  || die "settings.toml: theme must be system|light|dark, got: $MODE"
# Ghostty is the anchor: one theme line naming the GENERATED user themes
# (~/.config/ghostty/themes/dotfiles-{light,dark}, rendered from the same
# resolved palettes), pair when following the OS, single when pinned.
if [[ "$MODE" == system ]]; then
  want_theme="theme = light:dotfiles-light,dark:dotfiles-dark"
else
  want_theme="theme = $([[ $MODE == light ]] && echo dotfiles-light || echo dotfiles-dark)"
fi
[[ "$(grep '^theme = ' "$NEWHOME/.config/ghostty/config")" == "$want_theme" ]] \
  || die "ghostty theme line does not match the palette settings"
# The generated user themes carry the RESOLVED palettes -- every one of
# their 22 lines, compared against the resolver's own output in the
# colors step below. (A spot-check of two lines is not enough: a swapped
# slot rides the orphan-hex guard, because the wrong hex is still a hex
# the theme defines.)
# delta: git and lazygit render through the appearance-aware wrapper.
[[ -x "$NEWHOME/.local/bin/delta-theme" ]] \
  || die "~/.local/bin/delta-theme missing or not executable"
grep -q $'^\tpager = delta-theme$' "$NEWHOME/.gitconfig" \
  || die "git core.pager is not delta-theme"
grep -q 'command: delta-theme --paging=never' "$NEWHOME/.config/lazygit/config.yml" \
  || die "lazygit does not render through delta-theme"
# pi: the pair when following the OS, one theme when pinned; files are
# named dotfiles-{light,dark} regardless of which themes are active.
if [[ "$MODE" == system ]]; then want_pi="dotfiles-light/dotfiles-dark"
elif [[ "$MODE" == light ]]; then want_pi="dotfiles-light"
else want_pi="dotfiles-dark"; fi
[[ "$(sed -n 's/.*"theme": "\([^"]*\)".*/\1/p' "$NEWHOME/.pi/agent/settings.json")" == "$want_pi" ]] \
  || die "pi TUI theme setting does not match the mode"
for t in dotfiles-light dotfiles-dark; do
  [[ -f "$NEWHOME/.pi/agent/themes/$t.json" ]] \
    || die "pi theme $t.json missing from ~/.pi/agent/themes"
done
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
# The wrapper itself, hermetically: fake `defaults` + fake `delta`, both
# shadowed per state so the real OS appearance cannot leak into the result.
# In system mode both states are exercised; pinned modes must ignore the OS.
wrap="$WORK/wrap"
for st in dark light; do
  mkdir -p "$wrap/$st"
  printf '#!/bin/sh\nprintf "ARGV:%%s\\n" "$@"\n' > "$wrap/$st/delta"
  if [[ $st == dark ]]; then printf '#!/bin/sh\necho Dark\n' > "$wrap/$st/defaults"
  else printf '#!/bin/sh\nexit 1\n' > "$wrap/$st/defaults"; fi
  chmod +x "$wrap/$st/defaults" "$wrap/$st/delta"
done
ddark="none"; dlight="none"   # delta's syntax theme: always none -- diffs
                            # render in the terminal's own palette
run_case() { # $1 = expected wrapper state, $2 = simulated OS state
  out="$(env PATH="$wrap/$2:/usr/bin:/bin" \
        "$NEWHOME/.local/bin/delta-theme" extra </dev/null | tr '\n' ' ')"
  local syn; [[ $1 == dark ]] && syn="$ddark" || syn="$dlight"
  [[ "$out" == "ARGV:--$1 ARGV:--syntax-theme ARGV:$syn ARGV:extra " ]] \
    || die "delta-theme: mode=$MODE wanted=$1 os=$2 rendered: $out"
}
if [[ "$MODE" == system ]]; then
  run_case dark dark
  run_case light light
elif [[ "$MODE" == light ]]; then
  run_case light dark; run_case light light   # pinned: OS must not matter
else
  run_case dark dark; run_case dark light
fi
ok "Ghostty theme line, delta wrapper, and Pi theme match the settings"

step "colors: themes resolve on the fly, no orphan hexes"
# The palette system: the appearance settings (settings.toml, repo root)
# and the committed mirror (themes/, a verbatim copy of
# iTerm2-Color-Schemes' ghostty/ directory) -- templates resolve each
# name at apply time via
# scripts/theme.py. Guards, in order: both names
# resolve (this is the same call the templates make); every hex in a
# rendered output is one the resolved themes define (including files that
# should hold none); rendered surfaces carry the chosen themes' roles
# verbatim, not strays.
themeget "$LTHEME" roles.bg >/dev/null \
  || die "light_theme '$LTHEME' does not resolve from themes/ -- run scripts/themes-sync.sh"
themeget "$DTHEME" roles.bg >/dev/null \
  || die "dark_theme '$DTHEME' does not resolve from themes/ -- run scripts/themes-sync.sh"
# Every hex in any color-carrying output must come from the resolved
# themes -- including files that should hold none today (ps1, ghostty
# config, gitconfig, delta-theme, and the Pi extensions): a hardcoded
# color anywhere defeats the single-source design.
palhex="$(python3 "$SOURCE/scripts/theme.py" --hexes "$LTHEME" "$DTHEME")"
for f in "$NEWHOME/.pi/agent/themes/dotfiles-light.json" \
         "$NEWHOME/.pi/agent/themes/dotfiles-dark.json" \
         "$NEWHOME/.pi/agent/extensions/provider-usage.ts" \
         "$NEWHOME/.pi/agent/extensions/title-screen.ts" \
         "$NEWHOME/.config/zsh/ps1.zsh" \
         "$NEWHOME/.config/ghostty/config" \
         "$NEWHOME/.config/ghostty/themes/dotfiles-light" \
         "$NEWHOME/.config/ghostty/themes/dotfiles-dark" \
         "$NEWHOME/.config/herdr-app/settings.json" \
         "$NEWHOME/.config/herdr-app/themes/dotfiles-light.json" \
         "$NEWHOME/.config/herdr-app/themes/dotfiles-dark.json" \
         "$NEWHOME/.gitconfig" \
         "$NEWHOME/.tmux.conf" \
         "$NEWHOME/.local/bin/delta-theme"; do
  [[ -f "$f" ]] || die "expected rendered output missing: $f"
  for h in $(grep -hoE '#[0-9a-fA-F]{6}' "$f" | sort -u); do
    grep -qxF "$h" <<<"$palhex" \
      || die "$(basename "$f") carries hex $h, not defined by the active themes"
  done
done
# Herdr carries this same terminal palette in native JSON, slot for slot;
# the desktop setup harness below checks every field against the resolver.
# pi themes: the SSH guarantee, checked against the resolver's own
# output instead of restated constants. bg/fg/accents/grey ride the
# viewing terminal's slots, shades no slot can carry ride the xterm
# cube, and a hex that is not one of the two live tints would mean
# SSH'd pi is back to showing the rendering machine's opinion.
# Provenance: each accent role IS its palette entry, and pi rides that
# same slot -- a role mapped from a different entry would disagree with
# the terminal palette. The rendered themes are loaded as JSON and every
# colors reference resolved
# against the vars block: the old per-key templating failed `chezmoi
# apply` loudly on a bad name, the vars indirection renders fine -- pi
# would silently fall back to its built-in theme.
if ! python3 - "$LTHEME" "$DTHEME" "$NEWHOME" "$SOURCE" <<'PY'
import json, subprocess, sys
ltheme, dtheme, home, src = sys.argv[1:5]
py, script = "python3", src + "/scripts/theme.py"

def run(*args):
    return subprocess.run([py, script, *args], capture_output=True,
                          text=True, check=True).stdout

def parse_hex(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

ACCENT_SLOTS = {"red": 1, "green": 2, "yellow": 3,
                "blue": 4, "purple": 5, "aqua": 6}
for side, theme in (("light", ltheme), ("dark", dtheme)):
    data = json.loads(run(theme))
    term, roles = data["terminal"], data["roles"]
    piv = json.loads(run("--pi", theme))
    if piv["bg"] != "" or piv["fg"] != "":
        sys.exit("pi vars: bg/fg must ride the terminal defaults")
    for role, slot in ACCENT_SLOTS.items():
        if parse_hex(term["palette_%d" % slot]) != parse_hex(roles[role]):
            sys.exit("%s: roles.%s drifted from palette_%d" % (theme, role, slot))
        if piv[role] != slot:
            sys.exit("%s: pi var %s no longer rides its slot" % (theme, role))
    # grey family: slot 8 is the theme author's muted color by design
    # (roles.grey is a blend -- no identity to assert, just the slot)
    for k in ("grey", "grey_neutral", "grey_soft"):
        if piv[k] != 8:
            sys.exit("%s: pi var %s must ride slot 8" % (theme, k))
    # fg_bright: slot 15 on dark (verbatim palette_15), cube on light
    if piv["fg_bright"] == 15:
        if parse_hex(term["palette_15"]) != parse_hex(roles["fg_bright"]):
            sys.exit("%s: roles.fg_bright drifted from palette_15" % theme)
    elif not (isinstance(piv["fg_bright"], int) and 16 <= piv["fg_bright"] <= 255):
        sys.exit("%s: fg_bright must be slot 15 or a cube index" % theme)
    for k in ("grey_dim", "surface", "orange"):
        if not (isinstance(piv[k], int) and 16 <= piv[k] <= 255):
            sys.exit("%s: pi var %s must ride the xterm cube" % (theme, k))
    for k in ("tint_green", "tint_red"):
        if piv[k] != roles[k]:
            sys.exit("%s: pi var %s must stay the live-derived hex" % (theme, k))
    # the rendered theme file: valid JSON, vars exactly the --pi block,
    # every colors value a var name ("" = the terminal default)
    f = "%s/.pi/agent/themes/dotfiles-%s.json" % (home, side)
    t = json.load(open(f))
    if t["vars"] != piv:
        sys.exit("%s: rendered vars differ from the --pi output" % f)
    names = set(t["vars"]) | {""}
    for k, v in t["colors"].items():
        if v not in names:
            sys.exit("%s: colors.%s references unknown var %r -- pi would "
                     "silently fall back to its built-in theme" % (f, k, v))
    # the generated Ghostty user theme: EVERY line must be the resolved
    # palette (the shell used to spot-check 2 of 22 lines; a swapped slot
    # rode the orphan-hex guard because the wrong hex was still a theme
    # hex -- but it would make the viewing terminal display the wrong color)
    f = "%s/.config/ghostty/themes/dotfiles-%s" % (home, side)
    want = ["palette = %d=%s" % (i, term["palette_%d" % i]) for i in range(16)]
    want += ["%s = %s" % (k, term[k]) for k in (
        "background", "foreground", "cursor-color", "cursor-text",
        "selection-background", "selection-foreground")]
    got = [l.rstrip("\n") for l in open(f) if not l.startswith("#")]
    if got != want:
        sys.exit("%s: not the resolved %s palette\n  got:  %r\n  want: %r"
                 % (f, theme, got, want))
    print("  ok  %s: slots + provenance verified; dotfiles-%s refs resolve"
          % (theme, side))
PY
then
  die "pi vars left the slot/cube/tint discipline, or a theme ref dangles (see above)"
fi
for side in light dark; do
  f="$NEWHOME/.pi/agent/themes/dotfiles-$side.json"
  for want in '"bg": ""' '"red": 1' '"grey": 8'; do
    grep -qF "$want" "$f" || die "$f: slot $want did not render"
  done
done
ok "themes resolve, no orphan hexes, roles verbatim, pi follows the terminal"

step "theme mirror: committed, provenance recorded, out of HOME"
# The mirror is what freed apply from needing Ghostty installed. Guards:
# it ships with the repo (SOURCE.md names the upstream it is rooted in),
# it never lands in $HOME, and -- behaviorally, not by grepping the
# resolver for path strings -- the resolver consults NOTHING but the
# mirror: with themes/ absent it must fail with the pointed
# missing-mirror message. A resolver that reached for Ghostty's app
# bundle, an XDG config dir, or the network instead of a missing mirror
# would sail past a string match; it cannot sail past a missing input it
# actually needed.
[[ -f "$SOURCE/themes/SOURCE.md" ]] \
  || die "themes/SOURCE.md is missing -- the mirror's provenance record"
grep -q "mbadolato/iTerm2-Color-Schemes" "$SOURCE/themes/SOURCE.md" \
  || die "themes/SOURCE.md does not name the upstream repo"
[[ ! -e "$NEWHOME/themes" ]] \
  || die "the theme mirror leaked into \$HOME -- check .chezmoiignore"
aside="$SOURCE/.themes-aside.$$"
mv "$SOURCE/themes" "$aside"
rc=0; out="$(python3 "$SOURCE/scripts/theme.py" "Flexoki Light" 2>&1)" || rc=$?
mv "$aside" "$SOURCE/themes"
[[ $rc -ne 0 ]] || die "resolver succeeded with themes/ absent"
[[ "$out" == *"mirror is missing"* ]] \
  || die "missing-mirror failure is not the pointed message: $out"
ok "mirror present with provenance; never applied; resolver needs nothing else"

step "pi vars: sparse custom themes ride hexes, not defaulted slots"
# Every catalog theme ships a full 16-color palette, but a hand-written
# theme (DOTFILES_THEMES) can leave slots out -- the resolver
# defaults them to the background hex. Riding such a slot as an index
# would show an unrelated color from the viewing terminal's palette.
sparse="$WORK/sparse-themes"; mkdir -p "$sparse"
cat > "$sparse/SparseTest" <<'CONF'
background = #101010
foreground = #e0e0e0
palette = 0=#101010
palette = 2=#00cc00
CONF
spiv="$(DOTFILES_THEMES="$sparse" \
  python3 "$SOURCE/scripts/theme.py" --pi SparseTest)"
grep -qF '"green": 2' <<<"$spiv" \
  || die "sparse theme: a defined slot (green/2) must still ride the index"
grep -qF '"red": "#101010"' <<<"$spiv" \
  || die "sparse theme: a defaulted slot (red/1) must emit the role hex"
grep -qF '"fg_bright": "#101010"' <<<"$spiv" \
  || die "sparse theme: defaulted palette_15 must emit the role hex"
sred="$(DOTFILES_THEMES="$sparse" \
  python3 "$SOURCE/scripts/theme.py" --get SparseTest roles.red)"
[[ "$sred" == "#101010" ]] \
  || die "sparse theme: roles.red should be the defaulted background hex"
ok "sparse themes: defined slots ride indices, defaulted slots ride hexes"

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

step "pi wrapper: new sessions only, named after the project or topic"
# The wrapper in .zshrc: `pi` always starts a NEW tmux session wrapped
# around a new pi conversation -- rejoining is explicit `tmux attach -t`,
# which lands straight inside the running pi. Fake tmux/pi shims stand in
# for the real binaries; PI_TMUX_WRAP=force substitutes for the tty this
# harness cannot provide (that one branch runs for real in manual use;
# the probe itself gets a real pty in its own step below). Non-tty runs
# fall back dark, so every wrapped case here expects dotfiles-dark.
wbin="$WORK/wbin"; mkdir -p "$wbin"
SESS="$WORK/wrap-sessions"; TLOG="$WORK/wrap-tmux.log"; PLOG="$WORK/wrap-pi.log"
: > "$SESS"; : > "$TLOG"; : > "$PLOG"
cat > "$wbin/tmux" <<SH
#!/usr/bin/env bash
# fake tmux: has-session/list-sessions read \$FAKE_SESS (one name/line);
# new-session records its argv in \$FAKE_LOG and mints the name.
case "\$1" in
  has-session)   grep -qxF "\${3#=}" "\$FAKE_SESS" && exit 0; exit 1 ;;
  list-sessions) cat "\$FAKE_SESS" ;;
  new-session)
    printf '%s\n' "\$*" >> "\$FAKE_LOG"
    while [[ \$# -gt 0 ]]; do
      [[ \$1 == -s ]] && printf '%s\n' "\$2" >> "\$FAKE_SESS"
      shift
    done ;;
esac
SH
cat > "$wbin/pi" <<SH
#!/bin/sh
echo "pi \$*" >> "\$FAKE_PI"
SH
chmod +x "$wbin/tmux" "$wbin/pi"
wrap_zsh() {  # $1 = cwd, $2 = pi args, $3 = optional retired TUI marker
  env -i HOME="$NEWHOME" TERM=xterm-256color SHELL=/bin/zsh \
      PATH="$wbin:/usr/bin:/bin" FAKE_SESS="$SESS" FAKE_LOG="$TLOG" \
      FAKE_PI="$PLOG" PI_TMUX_WRAP=force HC_TERMINAL_ID= HERDR_ENV="${3:-}" \
      /bin/zsh -l -i -c "PATH=\"$wbin:/usr/bin:/bin\"; cd '$1' && pi $2" 2>&1
}
proj="$WORK/demoproj"; mkdir -p "$proj"
# 1. topic-named session, args passed through, hint printed
rc=0; out="$(wrap_zsh "$proj" "-n 'Auth Refactor'")" \
  || { rc=$?; die "case-1 inner zsh exited $rc -- output: $out"; }
grep -qF 'new-session -s auth-refactor command pi --use-theme dotfiles-dark -n Auth\ Refactor' "$TLOG" \
  || die "topic naming/passthrough wrong: $(tail -1 "$TLOG")"
grep -qxF auth-refactor "$SESS" || die "topic session not minted"
[[ "$(cat "$PLOG")" == "" ]] || die "fake pi must not run at wrapper time"
[[ "$out" == *'detach Ctrl-b d'* ]] || die "creation hint missing: $out"
# 2. default name from the project dir; numbered siblings on collision
: > "$TLOG"; printf 'demoproj\ndemoproj-2\n' > "$SESS"
rc=0; out2="$(wrap_zsh "$proj" "")" \
  || { rc=$?; die "case-2 inner zsh exited $rc -- output: $out2"; }
grep -qF 'new-session -s demoproj-3 command pi --use-theme dotfiles-dark' "$TLOG" \
  || die "collision numbering wrong: $(tail -1 "$TLOG")"
# 3. an explicitly taken topic refuses -- nothing silently renamed
: > "$TLOG"; printf 'auth-refactor\n' > "$SESS"
rc=0; out="$(wrap_zsh "$proj" '-n auth-refactor')" || rc=$?
(( rc != 0 )) || die "taken topic should exit nonzero"
[[ ! -s "$TLOG" ]] || die "taken topic must not create a session"
[[ "$out" == *'tmux attach -t auth-refactor'* ]] || die "rejoin hint missing: $out"
# 3b. a user-supplied --use-theme is an interactive-run flag: the session
# still wraps (it is not one-shot like -p/--help), but the wrapper must
# not stack its own detected theme on top of the user's choice
: > "$TLOG"; printf 'demoproj\n' > "$SESS"
rc=0; out="$(wrap_zsh "$proj" '--use-theme my-theme')" \
  || { rc=$?; die "case-3b inner zsh exited $rc -- output: $out"; }
grep -qF 'new-session -s demoproj-2 command pi --use-theme my-theme' "$TLOG" \
  || die "user --use-theme must wrap exactly as given: $(tail -1 "$TLOG")"
grep -qF 'dotfiles-' "$TLOG" \
  && die "user --use-theme must suppress the detected theme injection"
# The retired TUI marker no longer bypasses wrapping.
: > "$TLOG"; : > "$SESS"; : > "$PLOG"
wrap_zsh "$proj" "" 1 >/dev/null \
  || die "retired HERDR_ENV marker wrapper run failed"
grep -qF 'new-session -s demoproj command pi --use-theme dotfiles-dark' "$TLOG" \
  || die "retired HERDR_ENV marker must not bypass wrapping"
[[ ! -s "$PLOG" ]] || die "retired TUI marker unexpectedly ran bare pi"
# 4. guards: all fall through to plain pi, never touching tmux
guard_plain() {  # $1 = extra env, $2 = pi args
  : > "$TLOG"; : > "$PLOG"
  env -i HOME="$NEWHOME" TERM=xterm-256color SHELL=/bin/zsh \
      PATH="$wbin:/usr/bin:/bin" FAKE_SESS="$SESS" FAKE_LOG="$TLOG" \
      FAKE_PI="$PLOG" PI_TMUX_WRAP=force $1 \
      /bin/zsh -l -i -c "PATH=\"$wbin:/usr/bin:/bin\"; cd '$proj' && pi $2" \
      >/dev/null 2>&1
  [[ -s "$PLOG" ]] || die "guard($1 $2): pi never ran"
  [[ ! -s "$TLOG" ]] || die "guard($1 $2): wrapper must not touch tmux"
}
guard_plain "TMUX=yes" ""
guard_plain "HC_TERMINAL_ID=t1" ""  # desktop/core: same persistence + visibility
guard_plain "HC_TERMINAL_ID=t1" "-n 'Desktop Session' --use-theme my-theme"
[[ "$(cat "$PLOG")" == 'pi -n Desktop Session --use-theme my-theme' ]] \
  || die "desktop/core guard must preserve pi arguments without injecting a theme"
guard_plain "" "-p 'quick one'"
guard_plain "" "--mode json 'hello'"
guard_plain "" "--help"
guard_plain "" "list"
guard_plain "PI_TMUX_WRAP=never" ""
# from $HOME: plain pi even with everything else in place. HOME is
# normalized to its physical path first: mktemp yields /var/folders/...
# but cd resolves /var -> /private/var, and the guard compares strings.
homep=$(cd "$NEWHOME" && /bin/pwd -P)
: > "$TLOG"; : > "$PLOG"
env -i HOME="$homep" TERM=xterm-256color SHELL=/bin/zsh \
    PATH="$wbin:/usr/bin:/bin" FAKE_SESS="$SESS" FAKE_LOG="$TLOG" \
    FAKE_PI="$PLOG" PI_TMUX_WRAP=force \
    /bin/zsh -l -i -c "PATH=\"$wbin:/usr/bin:/bin\"; cd '$homep' && pi" \
    >/dev/null 2>&1
[[ -s "$PLOG" && ! -s "$TLOG" ]] || die "from \$HOME pi must run plain"
# no tmux binary on PATH: plain pi, no crash. The payload PATH drops
# /usr/bin entirely -- CI runner images may SHIP tmux there, which would
# turn this case into a real (failing) attach; nothing in the payload
# needs coreutils, so the shim dir alone is enough.
nobin="$WORK/nobin"; mkdir -p "$nobin"
cp "$wbin/pi" "$nobin/pi"; : > "$PLOG"
env -i HOME="$NEWHOME" TERM=xterm-256color SHELL=/bin/zsh \
    PATH="$nobin:/usr/bin:/bin" FAKE_PI="$PLOG" PI_TMUX_WRAP=force \
    /bin/zsh -l -i -c "PATH='$nobin'; cd '$proj' && pi" \
    >/dev/null 2>&1 || true
[[ -s "$PLOG" ]] || die "without tmux the wrapper must fall through to pi"
# 5. `pi update` triage, classified by pi's target grammar: the wrapper
# requires an EXPLICIT package or model-catalog target and refuses
# everything else -- bare update, self/pi aliases (including behind
# --extensions), --self/--force/--all, targetless trust flags in any
# spelling (-a/-na/--approve/--no-approve), empty positionals, and any
# unlisted flag, short or long (default-deny) -- with the brew path. The
# fake pi must never run for refused forms; explicit targets fall
# through to plain pi -- verbatim, and never as a tmux session, under
# force-wrap and PI_TMUX_WRAP=never alike.
: > "$TLOG"; : > "$PLOG"
rc=0; out="$(wrap_zsh "$proj" "update")" || rc=$?
(( rc != 0 )) || die "bare pi update must be refused"
[[ "$out" == *'brew upgrade pi-coding-agent'* ]] \
  || die "update refusal must name the brew path: $out"
[[ ! -s "$PLOG" ]] || die "refused pi update must not run pi"
for u in "--self" "--force" "--all" "--approve" "--no-approve" \
         "self" "pi" "--extensions self" "--extensions pi" \
         "--approve npm:@x/y" \
         "-a" "-na" "''" "-x" "--extension self" "--extension"; do
  : > "$PLOG"
  wrap_zsh "$proj" "update $u" >/dev/null 2>&1 \
    && die "pi update $u must be refused"
  [[ ! -s "$PLOG" ]] || die "pi update $u must not run pi"
done
for u in "--extensions" "--models" "npm:@gotgenes/pi-permission-system" \
         "--extension npm:@foo/bar"; do
  : > "$TLOG"; : > "$PLOG"
  wrap_zsh "$proj" "update $u" >/dev/null 2>&1 \
    || die "package-only pi update $u must pass through"
  grep -qxF "pi update $u" "$PLOG" \
    || die "pi update $u must reach pi verbatim: $(cat "$PLOG")"
  [[ ! -s "$TLOG" ]] || die "pi update $u must not spawn a tmux session"
done
guard_plain "PI_TMUX_WRAP=never" "update --extensions"
# refusal must not depend on the wrap mode: under PI_TMUX_WRAP=never the
# triage still fires (it precedes the wrap check entirely)
: > "$TLOG"; : > "$PLOG"
out="$(env -i HOME="$NEWHOME" TERM=xterm-256color SHELL=/bin/zsh \
    PATH="$wbin:/usr/bin:/bin" FAKE_SESS="$SESS" FAKE_LOG="$TLOG" \
    FAKE_PI="$PLOG" PI_TMUX_WRAP=never \
    /bin/zsh -l -i -c "PATH=\"$wbin:/usr/bin:/bin\"; cd '$proj' && pi update -a" 2>&1)" \
  && die "pi update -a must be refused under PI_TMUX_WRAP=never"
[[ "$out" == *'brew upgrade pi-coding-agent'* ]] \
  || die "never-mode refusal must name the brew path: $out"
[[ ! -s "$PLOG" ]] || die "never-mode refusal must not run pi"
[[ ! -s "$TLOG" ]] || die "never-mode refusal must not touch tmux"
ok "creates named sessions, never attaches; guards fall through to plain pi;
    pi update triaged: keg-touching refused, package-only passes through"

step "Herdr desktop: palettes, word-editing keys, migration boundaries"
[[ ! -e "$NEWHOME/.config/herdr/config.toml" ]] || die "legacy TUI config installed"
[[ ! -e "$NEWHOME/.pi/agent/extensions/herdr-agent-state.ts" ]] \
  || die "legacy TUI integration installed"
fresh_zsh '(( ! ${+functions[herdr]} ))' >/dev/null \
  || die "legacy herdr shell wrapper still defined"
python3 "$SOURCE/scripts/test-herdr-setup.py" "$NEWHOME" \
  || die "desktop Herdr setup harness failed"
ok "desktop cask + shared palettes/system/pins; word keys match Pi;
    upgrade preserves unrelated keys/runtime data; imports exclude app/core state"

step "tmux_wrap setting: on leaves the env alone, off defaults it to never"
# settings.toml (repo root) carries tmux_wrap = on|off. The committed value
# is "on": the applied ~/.zshrc carries no default and PI_TMUX_WRAP stays
# unset in interactive shells. "off" renders : ${PI_TMUX_WRAP:=never} into
# ~/.zshrc -- proven with a second apply against a settings file flipped to
# off (the resolver reads DOTFILES_SETTINGS_FILE, same override pattern as
# DOTFILES_THEMES).
[[ "$(python3 "$SOURCE/scripts/theme.py" --setting tmux_wrap)" == on ]] \
  || die "resolver: committed tmux_wrap must read 'on'"
grep -qF ': ${PI_TMUX_WRAP:=never}' "$NEWHOME/.zshrc" \
  && die "tmux_wrap=on must not render a PI_TMUX_WRAP default into ~/.zshrc"
fresh_zsh '[[ -z ${PI_TMUX_WRAP:-} ]]' >/dev/null \
  || die "tmux_wrap=on: PI_TMUX_WRAP must stay unset in interactive shells"
offsettings="$WORK/settings-off.toml"
sed 's/^tmux_wrap = "on"/tmux_wrap = "off"/' "$SOURCE/settings.toml" > "$offsettings"
offhome="$WORK/home-off"; mkdir -p "$offhome/gh"
cp -R "$NEWHOME/gh/skills" "$offhome/gh/skills"
DOTFILES_SETTINGS_FILE="$offsettings" \
  chezmoi --source "$SOURCE" --destination "$offhome" apply \
  || die "tmux_wrap=off: apply failed"
grep -qF ': ${PI_TMUX_WRAP:=never}' "$offhome/.zshrc" \
  || die 'tmux_wrap=off must render ": ${PI_TMUX_WRAP:=never}" into ~/.zshrc'
env -i HOME="$offhome" TERM=xterm-256color PATH="/usr/bin:/bin" \
    /bin/zsh -l -i -c '[[ ${PI_TMUX_WRAP:-} == never ]]' >/dev/null 2>&1 \
  || die "tmux_wrap=off: interactive shells must see PI_TMUX_WRAP=never"
badsettings="$WORK/settings-bad.toml"
sed 's/^tmux_wrap = "on"/tmux_wrap = "sometimes"/' "$SOURCE/settings.toml" > "$badsettings"
DOTFILES_SETTINGS_FILE="$badsettings" \
  python3 "$SOURCE/scripts/theme.py" --setting tmux_wrap >/dev/null 2>&1 \
  && die "resolver: an invalid tmux_wrap value must fail loudly"
ok "on leaves the env alone; off defaults it to never; invalid fails apply"

step "pinned theme mode: the wrapper never overrides the pin"
# theme = "light"|"dark" in settings.toml renders the single theme into
# pi's settings.json -- and --use-theme beats settings.json, so the
# wrapper must not inject one. The pin renders PI_THEME_PINNED into
# ~/.zshrc and the probe is skipped entirely: the pin wins no matter
# what the viewing terminal reports. (Committed settings stay system,
# so the main HOME must carry no pin.)
pinnedsettings="$WORK/settings-pinned.toml"
sed 's/^theme = "system"/theme = "dark"/' "$SOURCE/settings.toml" > "$pinnedsettings"
pinnedhome="$WORK/home-pinned"; mkdir -p "$pinnedhome/gh"
cp -R "$NEWHOME/gh/skills" "$pinnedhome/gh/skills"
DOTFILES_SETTINGS_FILE="$pinnedsettings" \
  chezmoi --source "$SOURCE" --destination "$pinnedhome" apply \
  || die "theme=dark: apply failed"
grep -qF 'PI_THEME_PINNED="dark"' "$pinnedhome/.zshrc" \
  || die 'theme=dark must render PI_THEME_PINNED="dark" into ~/.zshrc'
[[ "$(sed -n 's/.*"theme": "\([^"]*\)".*/\1/p' "$pinnedhome/.pi/agent/settings.json")" == "dotfiles-dark" ]] \
  || die "theme=dark: pi settings.json must carry the single dark theme"
# Herdr pins appearance but always renders the same pair of palette files.
grep -qF '"appearance": "dark"' "$pinnedhome/.config/herdr-app/settings.json" \
  || die "theme=dark: Herdr appearance is not pinned"
for side in light dark; do
  cmp -s "$NEWHOME/.config/herdr-app/themes/dotfiles-$side.json" \
    "$pinnedhome/.config/herdr-app/themes/dotfiles-$side.json" \
    || die "theme=dark: Herdr $side palette must not change with the mode"
done
grep -qF ': ${PI_TMUX_WRAP:=never}' "$pinnedhome/.zshrc" \
  && die "tmux_wrap=on must stay silent even when the theme is pinned"
: > "$TLOG"; : > "$SESS"; : > "$PLOG"
rc=0; out="$(env -i HOME="$pinnedhome" TERM=xterm-256color SHELL=/bin/zsh \
      PATH="$wbin:/usr/bin:/bin" FAKE_SESS="$SESS" FAKE_LOG="$TLOG" \
      FAKE_PI="$PLOG" PI_TMUX_WRAP=force \
      /bin/zsh -l -i -c "PATH=\"$wbin:/usr/bin:/bin\"; cd '$proj' && pi" 2>&1)" \
  || { rc=$?; die "pinned wrapper run exited $rc -- output: $out"; }
grep -qF 'new-session -s demoproj command pi' "$TLOG" \
  || die "pinned mode must still wrap in tmux: $(tail -1 "$TLOG")"
grep -qF -- '--use-theme' "$TLOG" \
  && die "pinned mode must not inject --use-theme (it would beat the pin)"
! grep -qF 'PI_THEME_PINNED=' "$NEWHOME/.zshrc" \
  || die "theme=system (committed) must not render a pin into ~/.zshrc"
ok "pin renders, wraps without --use-theme; system mode stays unpinned;
    Herdr appearance is pinned with both palettes unchanged"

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

step "theme probe: reply parsing on a real pty"
# __pi_theme_side needs a tty, so wrap_zsh above cannot exercise it --
# and the tty is exactly where its bugs live: the 997;1/2 mapping, the
# gamma-corrected luminance threshold, the OSC 11 reply formats, and
# typeahead preservation. Drive the applied ~/.zshrc's own function from
# a pty (python stdlib), answering its queries the way a terminal would:
# an inverted mapping, a naive /255 average, a narrow rgb: regex, or an
# 'n'-terminated read loop each fail a case below.
if ! python3 -u - "$NEWHOME" <<'PY'
import os, pty, re, select, signal, sys, time
signal.alarm(240)
home = sys.argv[1]

# compinit asks "Ignore insecure directories and continue [y] or abort
# compinit [n]?" when it finds fpath dirs owned by neither root nor the
# job's uid — some CI runner images ship exactly that, and this harness is
# the one place the test tree gets a tty, so the question can actually be
# asked and would block the shell before the probe ever runs. Answer every
# occurrence (each is a read -k1, no newline). On real machines the prompt
# never appears and this is inert.
COMPINIT_PROMPT = b"[y] or abort compinit [n]"

def run_case(name, dsr_feed, osc_feed, want, want_typed=None, timeout=15):
    pid, fd = pty.fork()
    if pid == 0:
        env = {"HOME": home, "TERM": "xterm-256color",
               "PATH": "/usr/bin:/bin", "LC_ALL": "C"}
        os.execve("/bin/zsh", ["/bin/zsh", "-i", "-c",
                  '__pi_theme_side; print -r -- "RESULT=$REPLY"; '
                  'print -r -- "TYPED=${__pi_typed}"'], env)
    buf = b""
    fed_dsr = fed_osc = False
    compinit_answers = 0
    deadline = time.time() + timeout
    while time.time() < deadline:
        r, _, _ = select.select([fd], [], [], 0.2)
        if not r:
            continue
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        # split-safe (matched against everything read so far); one 'y'
        # per occurrence, however many compinits end up asking
        pending = buf.count(COMPINIT_PROMPT) - compinit_answers
        if pending > 0:
            os.write(fd, b"y" * pending)
            compinit_answers += pending
        if not fed_dsr and b"\x1b[?996n" in buf:
            fed_dsr = True
            if dsr_feed is not None:
                os.write(fd, dsr_feed)   # typeahead first, then the reply
        if not fed_osc and b"\x1b]11;?" in buf:
            fed_osc = True
            if osc_feed is not None:
                os.write(fd, osc_feed)
        if b"TYPED=" in buf:
            break
    try:
        os.kill(pid, 9); os.waitpid(pid, 0)
    except Exception:
        pass
    try:
        os.close(fd)
    except OSError:
        pass
    text = buf.decode("utf-8", "replace")
    m = re.search(r"RESULT=(\w+)", text)
    got = m.group(1) if m else None
    typed = None
    if "TYPED=" in text:
        typed = text.split("TYPED=", 1)[1].split("\r")[0].split("\n")[0]
    if got != want or (want_typed is not None and typed != want_typed):
        # Diagnostics for exactly the situation that once failed this
        # step silently: what did the child print, and is it alive,
        # stopped, or gone?
        print("  FAIL %s: result=%r typed=%r (want %r/%r) buflen=%d"
              % (name, got, typed, want, want_typed, len(buf)))
        print("       raw tail: %r" % buf[-300:])
        return False
    print("  ok  %s" % name)
    return True

G = b"\x1b[?997;9n"   # scheme report naming no known side -> OSC fallback
cases = [
    # kitty-spec mapping: 997;1 = dark, 997;2 = light (the branch under
    # review shipped this inverted -- every reporting terminal got the
    # wrong theme, and the OSC fallback never ran to correct it)
    ("scheme report 997;1 -> dark",   b"\x1b[?997;1n", None, "dark", ""),
    ("scheme report 997;2 -> light",  b"\x1b[?997;2n", None, "light", ""),
    # OSC 11 replies in every shape pi's own parser accepts
    ("OSC #RRGGBB light",             G, b"\x1b]11;#ffffff\x07", "light", ""),
    ("OSC #RRGGBB dark",              G, b"\x1b]11;#000000\x07", "dark", ""),
    ("OSC rgb:16-bit light",          G, b"\x1b]11;rgb:ffff/ffff/ffff\x07", "light", ""),
    ("OSC rgb:16-bit dark, ST-ended", G, b"\x1b]11;rgb:0000/0000/0000\x1b\\", "dark", ""),
    ("OSC #RRRRGGGGBBBB light",       G, b"\x1b]11;#ffffffffffff\x07", "light", ""),
    ("OSC rgba:, alpha ignored",      G, b"\x1b]11;rgba:ffff/ffff/ffff/ffff\x07", "light", ""),
    # pi's luminance is gamma-corrected: these mid-tones are DARK even
    # though a naive weighted-average of /255 calls them light
    ("OSC #999999 -> dark (gamma)",   G, b"\x1b]11;rgb:9999/9999/9999\x07", "dark", ""),
    ("OSC #b4b4b4 -> dark (gamma)",   G, b"\x1b]11;#b4b4b4\x07", "dark", ""),
    ("OSC #c8c8c8 -> light",          G, b"\x1b]11;#c8c8c8\x07", "light", ""),
    # keystrokes during the probe are preserved verbatim and re-injected
    # into the session -- including 'n's, which must not end the reply
    # read, and arrow keys, which must not be mistaken for reports
    ("typeahead 'n's + arrow kept",   b"nn\x1b[D\x1b[?997;2n", None, "light", "nn\x1b[D"),
    ("arrow key before reply kept",   b"\x1b[A\x1b[?997;1n", None, "dark", "\x1b[A"),
    ("typeahead between queries",     G, b"hi\x1b]11;#ffffff\x07", "light", "hi"),
    # a terminal that answers nothing keeps pi's own fallback
    ("no reply -> dark fallback",     None, None, "dark", ""),
]
if not all([run_case(*c) for c in cases]):
    sys.exit(1)
PY
then
  die "theme probe misparsed a reply (see above)"
fi
ok "997 mapping, gamma threshold, OSC formats, typeahead all correct"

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
