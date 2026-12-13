# AGENTS.md

Guidance for coding agents working in this repo (pi, Claude Code,
or anything else that reads the cross-agent AGENTS.md convention).

## What this is

A chezmoi-managed dotfiles repo for an agent-focused terminal workflow:
ttt, the zsh shell shared by every terminal and SSH session, Ghostty
(SSH terminfo), Git tooling (delta, lazygit), tmux (detachable
sessions), Herdr desktop/core, and the pi coding agent (GPT-6 via
ChatGPT/Codex by default, with Z.ai/GLM also available).

`docs/` at the repo root (never installed -- see `.chezmoiignore`) holds one
page per tool plus `docs/developing.md`, the long-form maintainer guide:
edit loop, test pyramid, common tasks, rollback. This file is the condensed
agent-facing version of those rules -- keep the two in step when either
changes.

**macOS only.** The repo is optimized for one install target: a Mac with
Homebrew and zsh. The only remote story is being SSH'd *into* the Mac.
Nothing supports installing on Linux or WSL, and cross-platform machinery
(OS.linux? gates, distro caveats, Linux CI, alternate install paths) should
not be reintroduced.

**Terminal environment, not fleet provisioning.** This repo owns shared
outbound SSH aliases and offline config tests. The private
[ssh-setup runbook](https://github.com/brucepucci/ssh-setup) owns infrastructure
onboarding, network/security expectations, recovery, and live verification
records. Do not duplicate those procedures here or make apply enable servers,
grant access, distribute credentials, or change firewall/router/tailnet policy.
See docs/ssh.md for the integration boundary; apply must not depend on the
private repo.

- **Source of truth:** this repo.
- **Target:** the files chezmoi manages in `$HOME` — build artifacts.
  **Never edit them directly.** Edit here, then `chezmoi apply`.
- `private_` prefix exists because `~/.config` is mode 0700; chezmoi preserves that.
- `dot_` prefix maps to a leading `.` in the target. Any dotfile nested inside a
  managed directory **must** use it — chezmoi silently skips source entries
  starting with a literal `.`.

## Architecture

```
Brewfile                   # Homebrew installs stock ttt; setup trusts only
                            # the upstream formula (docs/ttt.md)
dot_zshrc                  # interactive shell: options, history, aliases,
                            # EDITOR/VISUAL (ttt-editor, otherwise vim),
                            # clipboard helpers (clipcopy/clippaste, over
                            # pbcopy/pbpaste), prompt; pi() only guards
                            # Homebrew self-updates. Guarded fzf /
                            # zsh-autosuggestions / zsh-syntax-highlighting
                            # blocks after compinit; syntax-highlighting is
                            # sourced LAST (it wraps ZLE widgets at load).
                            # Ctrl+Enter runs the autosuggestion as-is,
                            # Ctrl+Option+Enter accepts (both no-ops else;
                            # Ghostty-scoped, csi-u twins for tmux);
                            # Option+forward-delete (fn+Delete) kills the
                            # next word (pi parity).
dot_zprofile               # login-shell PATH (Homebrew, ~/.local/bin)
dot_local/bin/executable_ttt-editor  # ~/.local/bin: blocking ttt launcher
dot_gitconfig.tmpl         # Git calls delta directly
private_dot_ssh/private_hosts.conf # Mac SSH address book only; ~/.ssh/config,
                            # private keys, agent settings, and authorized_keys
                            # remain unmanaged (docs/ssh.md); offline alias,
                            # identity-separation, and custom-key import
                            # boundary checks run in the smoke test
dot_tmux.conf              # tmux, minimal on purpose: pi's extended-keys
                            # (Shift+Enter survives the tmux layer) + OSC52
                            # clipboard + truecolor + mouse-wheel copy-mode
                            # scrollback. Detach/reattach only --
                            # local window management stays Ghostty's job
private_dot_zsh/secrets.example.zsh   # template for ~/.zsh/secrets.zsh
private_dot_config/ttt/modify_private_settings.json # pin built-in Ukiyo-e only
run_once_before_91-retire-ttt-theme.sh.tmpl # one-time removal of legacy ttt theme/selection
private_dot_config/zsh/ps1.zsh       # the prompt (git state, duration, exit
                            # code); fully indexed colors 0-15 -- static, follows
                            # whatever theme the terminal runs
private_dot_config/ghostty/config # Cursor Light/Vague + SSH terminfo, no shell settings;
                            # SSH never forwards the bundle's TERMINFO
private_dot_config/herdr-app/settings.json # telemetry off, Paper/Ink;
                            # four word keys patched by the after-apply hook;
                            # other keys/core config/runtime remain unmanaged;
                            # cask herdr-app + explicit core onboarding
dot_pi/agent/              # keybindings.json — word navigation/deletion defaults;
                            # settings.json.tmpl — models, effort and packages;
                            # extensions/provider-usage.ts — a
                            # footer row with plan quota (z.ai, Claude Pro
                            # OAuth, ChatGPT/Codex OAuth) and output tok/s
                            # for the active provider;
                            # extensions/title-screen.ts — the startup splash:
                            # the pi logo mark in Pi's output-text role at a
                            # small left indent, captioned
                            # with the model + effort at install (roles only;
                            # re-installed on every session switch;
                            # /builtin-header restores pi's own header);
                            # extensions/private_pi-permission-system/
                            # config.json — global approval policy, copied as-is
                            # for the npm-installed permission gate (docs/pi.md)
dot_agents/skills/         # personal Pi skills, installed as files in
                            # ~/.agents/skills/ for auto-discovery
.agents/skills/chezmoi-runbook/SKILL.md # project-local verification skill;
                            # thin entry point to AGENTS.md + docs/developing.md;
                            # discovered in this repo, never installed to HOME
docs/                      # repo-level docs, never installed: one page per
                            # tool + developing.md (the maintainer guide)
```

## Rules for this config

**macOS only.** The target is a Mac with Homebrew and zsh; SSH *into* the
Mac is the supported remote case. Do not add
cross-platform branches, Linux CI, or "works on distro X" caveats — if a
change only makes sense on another OS, it does not belong here.

**One shell everywhere.** `~/.zshrc` + `~/.zprofile` + `~/.config/zsh/ps1.zsh`
are the only shell config; every terminal and SSH session reads them. The
Ghostty config sets nothing shell-related — do not reintroduce a ZDOTDIR or
shell env lines there. History is one shared file, `~/.zsh_history`.

**Herdr: desktop + core only.** Homebrew installs `herdr-app`; explicit
first-launch onboarding installs core (no formula). Vendor UI owns ongoing
app/core updates. Manage telemetry off and the built-in Paper/Ink pair;
allow only the settings file to be imported, not app keys, layouts, or themes.
An after-apply hook reconciles only four word-editing shortcuts in an existing
Herdr keys.json; other keys, core config, and runtime/layout geometry stay
unmanaged. On a fresh machine, open Herdr once, then apply again to patch its
vendor-generated keys. Pi's keybindings.json is managed; run `/reload` in open
Pi conversations after applying. Run Pi directly in a core terminal so its native OSC 7501 handshake and
status reports reach core.
Legacy TUI guards/wrapper/integration are retired. Apply removes the legacy
config/reporter and old dotfiles theme files, preserving runtime and personal
files; stopping/uninstalling is manual
after checking live sessions. For setup, migration, remote access, or
persistence changes, read docs/herdr.md; apply never stops services or installs
core.

**Secrets never go in this repo.** They live in `~/.zsh/secrets.zsh`
(`private_dot_zsh/secrets.example.zsh` is the template; the real file is in
`.chezmoiignore`). That includes the Z.ai key: `ZAI_API_KEY`. The default
ChatGPT/Codex provider is authenticated through pi's `/login`, which stores
provider credentials in `~/.pi/agent/auth.json` — unmanaged, never
committed. `/login` also supports Z.ai as an alternative to the environment
variable.

**Editor: ttt.** Use `ttt-editor` as a single executable for callers that
must wait. Manage only the `theme` setting, pinned to the built-in `ukiyo-e`.
The one-time migration removes the old dotfiles theme and selection. Neither
operation rewrites other settings or follows symlinked paths.
Apply retires only the exact Neovim paths formerly shipped here. For
installation, migration, and local/SSH checks, read [docs/ttt.md](docs/ttt.md).

**Colors: no shared theme system.** Set the palette in the viewing terminal
(in Rex, when using Rex). The prompt uses ANSI slots. Built-in themes are
selected for Ghostty (Cursor Light/Vague), Herdr (Paper/Ink), and ttt (Ukiyo-e).
`.chezmoiremove` retires only the exact
old theme files and delta wrapper; leave personal themes and runtime alone.
For Pi's settings writes, see [pi self-bumps](docs/developing.md#pi-self-bumps).

**Global skills: native files, explicit commands.** The folders in
`dot_agents/skills/` install `grilling`, `to-spec`, and `wait-what` into
`~/.agents/skills/` for Pi auto-discovery. Keep all three user-invoked only.
Edit here, apply, then `/reload`; no other checkout, manifest, or Pi `skills`
list. The one-time migration unlinks legacy `~/gh/skills` symlinks before
installing files, refuses name conflicts, and preserves the old checkout and
unrelated entries. See [global skills](docs/pi.md#global-skills) for migration.

## Agent skills

### Issue tracker
Use the current repository's GitHub Issues. See `docs/agents/issue-tracker.md`.

### Triage labels
Use the five default triage labels. See `docs/agents/triage-labels.md`.

### Domain docs
Single-context: root `GLOSSARY.md` and `docs/adr/`.
See `docs/agents/domain.md`.

## Verifying a change

Verification is required after every change and again before pushing or
opening a PR, whether or not a skill is invoked. The project-local skill at
`.agents/skills/chezmoi-runbook/SKILL.md` is a thin entry point to this file
and docs/developing.md; it copies no commands and is never installed to HOME.
Start pi in this repo, grant project trust, and use `/skill:chezmoi-runbook`
to request verification. AGENTS.md remains the source of truth; the smoke
test checks the skill's frontmatter, links, and local-only installation boundary.

For a separate checkout, use explicit `chezmoi --source=<checkout>` for
diff/apply and run scripts there; `chezmoi cd` selects the configured source,
not the current checkout.

```bash
scripts/smoke-test.sh       # scratch HOME: fresh install, upgrade, shell behavior
chezmoi diff                 # preview the live changes; apply only when intended
```

For changes to the editor's install or selection, also follow the manual
local and SSH checks in [docs/ttt.md](docs/ttt.md#verify).
