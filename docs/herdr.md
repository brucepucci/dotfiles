# Herdr — desktop app + core

[Herdr](https://herdr.dev) is one stack here: **herdr-app**, the native
macOS desktop client, backed by **herdr-core** and its `hc` CLI. Core owns
the terminals; the app is a view onto them. The legacy `herdr` terminal
UI is retired, not a second supported interface.

## Install and updates

```bash
brew bundle --file="$(chezmoi source-path)/Brewfile"   # includes cask herdr-app
# Or install just the app:
brew install --cask herdr-app
```

The cask installs the app and `herdr-app` command, **not core**. Open Herdr
and explicitly click **Install it for me** in first-launch onboarding to
install core, then verify `hc --version`. This required interactive step
is the supported setup; no extra setup script is needed. **There is no
`herdr-core` Homebrew formula**. Apply neither installs the backend nor
runs a downloaded installer.

Homebrew provides app installation, not exclusive update ownership. The
cask declares `auto_updates true`; use the vendor app's update UI for
ongoing app and compatible core updates. Bulk `brew upgrade` normally
skips auto-updating casks. See the tagged app implementation:
[setup.rs](https://github.com/herdrdev/herdr-app/blob/v0.1.13/src/setup.rs),
[core_bin.rs](https://github.com/herdrdev/herdr-app/blob/v0.1.13/src/core_bin.rs),
and [update.rs](https://github.com/herdrdev/herdr-app/blob/v0.1.13/src/update.rs).

Core's default login shell reads the same `~/.zprofile` and `~/.zshrc` as
other terminals. No custom shell command or core config is needed here.
Create a terminal in the app, change to a project, and run `pi`.

## Managed boundary

`private_dot_config/herdr-app/settings.json` installs
`~/.config/herdr-app/settings.json` with telemetry off and the built-in
**Paper** (light) and **Ink** (dark) themes. Herdr follows macOS appearance;
layout or theme-picker overrides take precedence over this app-wide default.

The app can rewrite this file when preferences such as zoom change.
Apply restores the repo's version; fold GUI preferences you want to keep
back into the source instead of expecting them to survive apply.

Only the settings file is imported. An after-apply hook patches the four
word-editing shortcuts below. Other keys, personal themes, runtime/state
(including layout geometry), and core config remain unmanaged. Apply does
not stop services, uninstall software, or erase runtime directories.

## Word-editing shortcuts

Every apply runs `scripts/herdr-word-keys.py` through
`run_after_95-herdr-word-keys.sh.tmpl`. It updates only these terminal bindings
in the destination's `~/.config/herdr-app/keys.json`, preserving other keys
and sections:

| Shortcut | Action |
|---|---|
| Option+Left | Move one word left |
| Option+Right | Move one word right |
| Option+Backspace | Delete the previous word |
| Option+Shift+Backspace | Delete the next word |

The sent bytes match zsh's Emacs bindings and the managed Pi keybindings.
These client-side shortcuts apply to both local and remote panes. Run
`chezmoi apply` on each Mac to install Pi's matching bindings there, then
`/reload` in its open Pi conversations.

On a fresh machine, first open Herdr so it generates its complete default
keys file, then apply again. The hook leaves a missing file absent rather
than creating an incomplete replacement; invalid JSON fails without being
overwritten. Repeated applies leave an already-correct file untouched.
`chezmoi diff` shows the hook, not a computed keys-file patch; dry-run never
executes it.

## Retired themes

Apply removes the two old dotfiles theme files, not layout state. If a
layout still references one of those names, select Paper or Ink in Herdr's
picker for the corresponding appearance. Do not reset layout state just to
change its colors.

## pi inside Herdr

Pi 1.5 reports agent state natively through the Program Status Protocol
(OSC 7501). Core receives those reports directly; **no legacy integration
extension is needed**. tmux blocks both the protocol handshake and status
reports, so Pi inside tmux may be absent from the app's Agents panel.
Launch directly in a core terminal instead of layering tmux underneath it.

`hc get <terminal-id>` shows the core's observed process and agent status.

## Persistence and remote access

- **Close the app:** core terminals and their processes keep running.
  Reopening the app reconnects to them.
- **Core updates:** running terminals are preserved across supported core
  updates; updating the backend is not the same as rebooting the Mac.
- **Reboot or loss of a terminal's program:** recovery restores kept shells,
  not running agents; it does not automatically rerun Pi. Use `pi -c` or
  `pi -r` to resume saved conversation context explicitly.
- **Another device:** this desktop app is not an SSH TUI. Keep the
  [tmux workflow](tmux.md) outside the app for SSH-first conversations,
  or use `hc attach <terminal-id>` to attach to a core terminal from a
  shell on the Mac. Access/security setup remains in the private
  [ssh-setup runbook](https://github.com/brucepucci/ssh-setup), not here.

## Migrate from the legacy TUI

Do this deliberately; apply performs only file cleanup, not process
migration. Install the desktop/core stack above and verify bare Pi appears
in its Agents panel before retiring the old workflow. Then open the old
`herdr` UI, inspect **all live sessions**,
and finish or safely stop work you need to preserve. Saved Pi transcripts
can be resumed later, but running processes cannot be transferred to core.
The legacy formula defines no Homebrew service. After finishing those
sessions, manually stop its daemon and uninstall the formula:

```bash
herdr server stop                 # destructive to any remaining live sessions
brew uninstall --formula herdr
```

Neither command is automated by apply. No broad `brew cleanup` or
runtime deletion is part of migration. Keep the old logs/session state
until you have verified the new stack; never remove the whole
`~/.config/herdr` directory as an apply step.

Apply the **checkout containing this migration**. The default chezmoi
source is `~/.local/share/chezmoi`; a separate checkout does not become the
source merely because it is the current directory. For this checkout:

```bash
brew bundle --file=/Users/bp/gh/dotfiles/Brewfile
chezmoi --source=/Users/bp/gh/dotfiles diff
chezmoi --source=/Users/bp/gh/dotfiles apply
```

No global chezmoi source change is needed. Apply removes only these legacy
Herdr targets (alongside unrelated retirements already listed in
`.chezmoiremove`):

- `~/.config/herdr/config.toml`
- `~/.pi/agent/extensions/herdr-agent-state.ts`

It preserves legacy runtime/state and unrelated Pi extensions, and leaves
unrelated app keys, app state, and core settings alone. Restart Pi or run `/reload` to
unload the removed extension; open a fresh app shell to pick up the new
wrapper. Confirm the app's Agents panel still receives Pi's native status.
