# ttt — terminal editor

[`ttt`](https://github.com/eugenioenko/ttt) is installed from its official
Homebrew tap by the [new-machine setup](../README.md#new-machine). The formula
installs a prebuilt binary for the Mac's architecture. Basic editing needs no
additional packages; the existing Git and ripgrep enable optional features.
Update it with `brew upgrade eugenioenko/ttt/ttt`.

Interactive zsh sets `EDITOR` and `VISUAL` to `ttt-editor` when `ttt` is
on PATH and `~/.local/bin/ttt-editor` is executable, or to `vim` otherwise.
The launcher runs `ttt --new-window` so Git waits even if `reuseWindow` is
enabled. Use `"$EDITOR" path/to/file` to run the configured editor. Direct
`ttt path/to/file` and `ttt .` still respect window reuse.
Use **Ctrl+S** to save, **Ctrl+Q** to quit, and **Ctrl+P** for the command
palette. The Mac terminal handles its own Command shortcuts: for example,
**⌘Q** is the terminal application's quit command, not the editor's.

For macOS cron edits, use `VISUAL=/usr/bin/vi crontab -e`. `crontab -e`
requires its temporary file to be edited in place, but ttt replaces it on save.

## Appearance

The repo no longer manages ttt settings or themes. On upgrade, a one-time
hook removes `~/.config/ttt/themes/dotfiles.json` and clears the top-level
`theme` setting only if it still names `dotfiles`. It keeps other settings
and personal themes and does not create settings on fresh installs. Back up
any local edits to the retired theme before applying.

`chezmoi diff` shows the hook, not the resulting settings patch. To see
what it would do from the repo root without modifying files, run:

```sh
chezmoi --source="$PWD" execute-template < run_once_before_91-retire-ttt-theme.sh.tmpl | sh -s -- --preview
```

The hook refuses symlinks on the migration paths and leaves malformed
settings untouched. After applying, open a new ttt session or run **Reload
Settings** in an existing one.

## Verify

After changing editor setup, check `ttt --version` and
`printf '%s\n' "$EDITOR" "$VISUAL"` in a new interactive zsh. Open a temporary
file with `"$EDITOR"` in your local terminal and again after SSH'ing into the
Mac. Edit, save, quit, and reopen it. Check readability in both light and
dark mode. If you use a tmux session, check there too.

With `reuseWindow` enabled and another `ttt` session open, stage a change
in a scratch Git repository and run `git commit`. Check that a separate
editor opens and Git waits. Save a message, quit, and check that Git used it.
Separately, quit without entering a message and check that Git aborts.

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
