# Ghostty — the terminal

The repo manages [appearance](#appearance) and [SSH terminfo integration](#ssh)
in `private_dot_config/ghostty/config` → `~/.config/ghostty/config`. The shared
shell config lives in [`.zshrc` and `.zprofile`](zsh.md).

## Appearance

Ghostty follows macOS appearance: built-in **Cursor Light** in light mode
and **Vague** in dark mode. They approximate Rex's Newsprint Fog and
Charcoal Atelier without copying or generating any palette files. Reload
Ghostty's configuration after applying the change.

## Why the XDG path

The config lives at `~/.config/ghostty/config`, not
`~/Library/Application Support/com.mitchellh.ghostty/config.ghostty`.
macOS Ghostty reads both and **merges** them when both exist, so keeping
only the XDG one means there is only ever one source of truth. If you ever
see a stray setting that isn't in the managed file, check for a leftover
file in Application Support.

## The font

Ghostty's default face is JetBrains Mono **Nerd Font** — the icon glyphs
used by the prompt and lazygit come from it. The Brewfile installs the font cask
(`font-jetbrains-mono-nerd-font`) so it's available for the *other*
terminals too — but Terminal.app and iTerm2 do not pick it up
automatically. If you use one of those, set the font by hand or icons
render as placeholder boxes. The shell itself needs nothing.

## Keybindings worth knowing

These are Ghostty **defaults**, not customizations — listed because the
whole workflow leans on them (splits put editing and review beside Pi):

| Key | Action |
|---|---|
| `⌘D` | Split right |
| `⌘⇧D` | Split down |
| `⌘[` / `⌘]` | Move between splits |
| `⌘T` | New tab |
| `⌘N` | New window |
| `⌘W` | Close split/tab |
| `⌘+` / `⌘-` | Font size |

Also relevant: Ghostty sends ctrl-modified Enters in the `modifyOtherKeys`
CSI form, which is what the zsh autosuggestion shortcuts (Ctrl-Enter /
Ctrl-Option-Enter) are built on — see [zsh.md](zsh.md#keybindings).

## SSH

Ghostty names itself `TERM=xterm-ghostty`, but the matching terminfo entry
ships **inside the app bundle**: Ghostty exports a `TERMINFO` var pointing
there for its own shells, and ssh does not forward it. A remote machine
asked to be a terminal it has no entry for gives the shell an empty
terminfo table — the prompt still renders, but zle redraws garble,
backspace dies, and autosuggestion ghost text smears into the line.
Terminal.app never shows this because it sends `TERM=xterm-256color`,
which every host knows.

The managed config enables `ssh-env,ssh-terminfo`, so the first `ssh`
typed in a Ghostty shell uploads and compiles the entry on the host
(`infocmp` locally, `tic` remotely, into `~/.terminfo`) and remembers it —
`ghostty +ssh-cache` lists the cache. A host where the install cannot land
(no `tic`, restricted shell) falls back to `TERM=xterm-256color` plus
propagated `COLORTERM`/`TERM_PROGRAM`, which works everywhere.

Two operational caveats:

- **A running Ghostty must be fully relaunched** after this config lands
  or changes. The feature list reaches new shells through the app's
  environment, and its hot-reload can miss an atomic file replace (the
  same quirk the [zsh-ghostty guard](zsh.md#the-legacy-zdtdir-guard)
  works around). `echo $GHOSTTY_SHELL_FEATURES` in a fresh window shows
  what the running app actually picked up.
- **The install cache is never re-verified against the remote.** The
  wrapper trusts the cache; if a host's `~/.terminfo` is wiped later (a
  fresh home dir, a reinstall), tell it so the next ssh re-heals:
  `ghostty +ssh-cache --remove=user@host`.

Manual fallback for connections made outside a Ghostty shell (scripts,
other terminals):

```bash
infocmp -x xterm-ghostty | ssh user@host -- tic -x -o ~/.terminfo -
```

Run it inside a Ghostty shell so `infocmp` can find the bundle entry.

## Division of labor with tmux

Local window management — windows, splits, tabs — stays Ghostty's job.
tmux exists only to make sessions **detachable** (reattach from a phone
over SSH). Ghostty and tmux never fight over the same responsibility; see
[tmux.md](tmux.md).
