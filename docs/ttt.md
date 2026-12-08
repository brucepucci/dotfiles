# ttt — terminal editor

[`ttt`](https://github.com/eugenioenko/ttt) is installed from its official
Homebrew tap by the [new-machine setup](../README.md#new-machine). The formula
installs a prebuilt binary for the Mac's architecture. Basic editing needs no
additional packages; the existing Git and ripgrep enable optional features.
Update it with `brew upgrade eugenioenko/ttt/ttt`.

Interactive zsh sets `EDITOR` and `VISUAL` to `ttt` when it's on PATH and to
`vim` otherwise. `ttt path/to/file` opens a file, and `ttt .` opens a workspace.
Use **Ctrl+S** to save, **Ctrl+Q** to quit, and **Ctrl+P** for the command
palette. The Mac terminal handles its own Command shortcuts: for example,
**⌘Q** is the terminal application's quit command, not the editor's.

## Appearance

Chezmoi installs `~/.config/ttt/themes/dotfiles.json` and changes only the
`theme` key in `~/.config/ttt/settings.json`. The editor uses the terminal's
default foreground and background and ANSI palette slots for its UI and
syntax. Light, dark, and pinned modes work through the viewing terminal,
just like the shell prompt. Over SSH, the client terminal supplies the
colors. Theme color names are tcell's ANSI aliases (for example, `maroon`
means slot 1, not a fixed shade). The optional terminal inside `ttt` keeps
its upstream ANSI palette.

No wrapper, theme plugin, or second set of palettes is installed. Other
preferences, keybindings, plugins, and personal themes stay unmanaged.
`chezmoi add` and `re-add` skip the live settings file; edit the source
modifier to change what apply owns. A manual theme change in `ttt` lasts
until the next `chezmoi apply`. Open a
new `ttt` session or run **Reload Settings** in an existing one after apply.

## Verify

After changing editor setup, check `ttt --version` and
`printf '%s\n' "$EDITOR" "$VISUAL"` in a new interactive zsh. Open a temporary
file in your local terminal and again after SSH'ing into the Mac. Edit, save,
quit, and reopen it. Check that the editor follows the terminal in both light
and dark mode. If you use a tmux session, check there too.

In a scratch Git repository, run `git commit` with a staged change and no
`-m`. Save a message, quit, then check that Git used the saved message.
Separately, quit without entering a message and check that Git aborts the
commit. These checks assume ttt's stock `reuseWindow` setting (off).

## Upgrade from Neovim

Install ttt via the Homebrew step before applying. Review `chezmoi diff`:
the migration retires the exact files listed in
[`.chezmoiremove`](../.chezmoiremove). Those paths are removed regardless of
content, so back up any local edits or personal files at the same paths before
applying. Other files under `~/.config/nvim/`, plugin data, cache, state, and
installed packages are left alone.

Removing Brewfile entries doesn't uninstall them. After verifying ttt locally
and over SSH, review and uninstall only packages you no longer use. Start with
`neovim`, `tree-sitter-cli`, and `lua-language-server`; keep `ruff`, `pyright`,
`ipython`, or `fd` if you use them independently. Avoid a blanket Brewfile
cleanup, which can remove unrelated packages.
