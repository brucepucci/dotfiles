# Git tooling — git, delta, lazygit, gh

Use Git/delta or standalone lazygit for review and staging, independently
of the editor.

**Managed files:**

| Source | Installs to | Job |
|---|---|---|
| `dot_gitconfig.tmpl` | `~/.gitconfig` | identity, delta pager, conflict style |
| `private_dot_config/git/ignore` | `~/.config/git/ignore` | global ignores |
| `private_dot_config/lazygit/config.yml` | `~/.config/lazygit/config.yml` | delta as lazygit's renderer |

## git (`~/.gitconfig`)

Deliberately small:

- **Identity** — name/email, `init.defaultBranch = main`.
- **`core.pager = delta`** — `git diff` and `git show` use delta directly.
- **`merge.conflictstyle = zdiff3`** — conflicts show the common ancestor
  *and* both sides' original text, which makes agent-generated conflict
  soup dramatically easier to read than the default.
- **`push.autoSetupRemote = true`** — `git push` on a fresh branch just
  works; no `--set-upstream` dance.
- **`diff.colorMoved`** — moved blocks get their own coloring instead of
  looking like delete+add pairs.

## delta

[delta](https://github.com/dandavison/delta) renders side-by-side, navigable
diffs with line numbers. The repo leaves delta's appearance and syntax
colors at their defaults.

## lazygit

Run `lazygit` in the shell to review, stage, commit, and browse history.
The managed config does two things:

- **diffs render through delta** (`delta --paging=never`), so what
  you see in lazygit matches what `git diff` shows in the shell — one diff
  vocabulary everywhere;
- footer off, Nerd Fonts v3 declared.

All lazygit keybindings are its defaults — press `?` inside it for the
full list. The few worth muscle memory:

| Key (inside lazygit) | Action |
|---|---|
| `space` | Stage / unstage file or hunk |
| `c` | Commit |
| `P` | Push (`p` pull) |
| `b` | Branches panel |
| `]` / `[` | Next / previous panel tab |
| `?` | Full keybinding list |
| `q` | Quit |

## gh (GitHub CLI)

Load-bearing for setup rather than daily work: this dotfiles repo is
**private**, so `chezmoi init` needs credentials — `gh auth login`
(choose HTTPS) plus `gh auth setup-git` installs the git credential
helper that makes the clone work. No SSH key is registered on the account,
so `--ssh` is not a fallback. (That setup-git write gets wiped by the next
`chezmoi apply` — this repo owns `~/.gitconfig` — so the helper is baked
into `dot_gitconfig.tmpl`, resolved at apply time; it exists to carry the
initial clone and agent/SSH pushes.) Beyond setup, `gh` is what opens PRs for
this repo's own workflow (see [developing.md](developing.md)).

## The workflow these pieces serve

Review with `git diff` or lazygit. Stage the hunks you want with `git add -p`
or lazygit, then read `git diff --cached` before committing. Interactive zsh
sets `EDITOR` and `VISUAL` to [`ttt-editor`](ttt.md) so Git waits
for the editor to close, with Vim as the fallback.
