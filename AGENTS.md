# AGENTS.md

Guidance for coding agents working in this repo (pi, Claude Code,
or anything else that reads the cross-agent AGENTS.md convention).

## What this is

A chezmoi-managed dotfiles repo for an agent-focused terminal workflow:
ttt, the zsh shell shared by every terminal and SSH session, Ghostty
(theme + SSH terminfo), Git tooling (delta, lazygit), tmux (detachable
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
dot_zshrc.tmpl              # interactive shell: options, history, aliases,
                            # EDITOR/VISUAL (ttt-editor, otherwise vim),
                            # clipboard helpers (clipcopy/clippaste, over
                            # pbcopy/pbpaste), prompt; the pi() wrapper --
                            # every new conversation gets
                            # its own named tmux session (never attaches) and
                            # probes the viewing terminal for the theme side;
                            # pi() goes bare inside Herdr desktop/core
                            # terminals (nonempty HC_TERMINAL_ID), even
                            # under PI_TMUX_WRAP=force; no legacy TUI guard
                            # TWO conditional renders: tmux_wrap=off defaults
                            # PI_TMUX_WRAP to never; a pinned theme renders
                            # PI_THEME_PINNED (the wrapper must not inject
                            # --use-theme over the pin). Guarded fzf /
                            # zsh-autosuggestions / zsh-syntax-highlighting
                            # blocks after compinit; syntax-highlighting is
                            # sourced LAST (it wraps ZLE widgets at load).
                            # Ctrl+Enter runs the autosuggestion as-is,
                            # Ctrl+Option+Enter accepts (both no-ops else;
                            # Ghostty-scoped, csi-u twins for tmux);
                            # Option+forward-delete (fn+Delete) kills the
                            # next word (pi parity).
dot_zprofile               # login-shell PATH (Homebrew, ~/.local/bin)
dot_local/bin/executable_delta-theme.tmpl   # ~/.local/bin: delta, colored for the
                            # configured mode/theme; git + lazygit call it
dot_local/bin/executable_ttt-editor  # ~/.local/bin: blocking ttt launcher
dot_gitconfig.tmpl         # delta fallback syntax-theme from the theme files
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
settings.toml              # THE SETTINGS users edit, visible at the repo
                            # root: theme (light|dark|system), light_theme,
                            # dark_theme -- names resolved against themes/,
                            # browsed in the iTerm2-Color-Schemes README
                            # gallery -- and tmux_wrap (on|off):
                            # whether pi conversations get tmux sessions
themes/                    # the committed theme mirror (never installed):
                            # a verbatim copy of iTerm2-Color-Schemes'
                            # ghostty/ directory; themes/SOURCE.md records
                            # the upstream SHA; scripts/themes-sync.sh
                            # refreshes it (by hand, never at apply time)
scripts/theme.py           # the resolver templates call at apply time (via
                            # chezmoi's `output`): parse+derive each theme
                            # from the vendored mirror -- no network or
                            # Ghostty/Herdr install needed for `chezmoi apply`
private_dot_config/ttt/   # one indexed theme; modify settings.theme only
private_dot_config/zsh/ps1.zsh       # the prompt (git state, duration, exit
                            # code); fully indexed colors 0-15 -- static, follows
                            # whatever theme the terminal runs
private_dot_config/ghostty/config.tmpl # terminal appearance + ssh terminfo — no shell settings;
                            # theme line names two GENERATED user themes in
                            # ~/.config/ghostty/themes/dotfiles-{light,dark}
                            # (pair or single, from the settings);
                            # shell-integration-features = ssh-env,ssh-terminfo
                            # auto-installs Ghostty's terminfo on SSH hosts
                            # (ssh never forwards the bundle's TERMINFO var —
                            # without the entry the remote zle garbles)
private_dot_config/ghostty/themes/      # those two theme files, rendered from
                            # the same resolved palettes every surface uses
private_dot_config/herdr-app/settings.json.tmpl # telemetry off + generated
                            # theme pair/mode from settings.toml; themes/
                            # dotfiles-{light,dark}.json.tmpl map the same
                            # terminal palettes as Ghostty (Herdr derives UI);
                            # four word keys patched by the after-apply hook;
                            # other keys/core config/runtime remain unmanaged;
                            # cask herdr-app + explicit core onboarding
dot_pi/agent/              # keybindings.json — word navigation/deletion defaults;
                            # settings.json.tmpl + themes/dotfiles-{light,dark}
                            # .json.tmpl — the pi TUI's themes, generated from
                            # the active themes' roles (stable file names);
                            # extensions/provider-usage.ts — a
                            # footer row with plan quota (z.ai, Claude Pro
                            # OAuth, ChatGPT/Codex OAuth) and output tok/s
                            # for the active provider;
                            # extensions/title-screen.ts — the startup splash:
                            # the pi logo mark in the output-text color
                            # (the text role — the dotfiles themes map it
                            # to the terminal's default foreground) at a
                            # small left indent, captioned
                            # with the model + effort at install (roles only;
                            # re-installed on every session switch;
                            # /builtin-header restores pi's own header);
                            # extensions/private_pi-permission-system/
                            # config.json — global approval policy, copied as-is
                            # for the npm-installed permission gate (docs/pi.md)
run_before_90-skill-links.sh.tmpl # every apply runs scripts/pi-skills.py:
                            # ~/gh/skills/enabled-skills.json selects symlinks
                            # in ~/.agents/skills/ for auto-discovery;
                            # no Pi path list, cache, copied payloads, or lock
.agents/skills/chezmoi-runbook/SKILL.md # project-local verification skill;
                            # thin entry point to AGENTS.md + docs/developing.md;
                            # discovered in this repo, never installed to HOME
docs/                      # repo-level docs, never installed: one page per
                            # tool + developing.md (the maintainer guide)
```

## Rules for this config

**macOS only.** The target is a Mac with Homebrew and zsh; SSH *into* the
Mac is the supported remote case (which is why the prompt and pi render in
indexed terminal slots that follow the viewing terminal). Do not add
cross-platform branches, Linux CI, or "works on distro X" caveats — if a
change only makes sense on another OS, it does not belong here.

**One shell everywhere.** `~/.zshrc` + `~/.zprofile` + `~/.config/zsh/ps1.zsh`
are the only shell config; every terminal and SSH session reads them. The
Ghostty config sets nothing shell-related — do not reintroduce a ZDOTDIR or
shell env lines there. History is one shared file, `~/.zsh_history`.

**Herdr: desktop + core only.** Homebrew installs `herdr-app`; explicit
first-launch onboarding installs core (no formula). Vendor UI owns ongoing
app/core updates. Manage telemetry off and the resolver-generated app
appearance/theme pair; allowlist only settings and those two theme files.
An after-apply hook reconciles only four word-editing shortcuts in an existing
Herdr keys.json; other keys, core config, and runtime/layout geometry stay
unmanaged. On a fresh machine, open Herdr once, then apply again to patch its
vendor-generated keys. Pi's keybindings.json is managed; run `/reload` in open
Pi conversations after applying. Default main
layout follows repo themes; layout theme/color overrides can take precedence. Pi 1.5 reports OSC 7501 natively; nonempty
`HC_TERMINAL_ID` skips tmux even under force so handshake/status reach core.
Legacy TUI guards/wrapper/integration are retired. Apply removes only the
legacy config/reporter, preserving runtime; stopping/uninstalling is manual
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
must wait. Manage one indexed theme and patch only `settings.json`'s `theme`
key. Refuse symlinked `.config`, ttt directories, or settings. Keep other
preferences, keymaps, plugins, and editor integrations unmanaged.
Apply retires only the exact Neovim paths formerly shipped here. For
installation, migration, and local/SSH checks, read [docs/ttt.md](docs/ttt.md).

**Colors: three appearance settings, one committed mirror.** Appearance
is edited only via `settings.toml` at the repo root (`theme`,
`light_theme`, `dark_theme` — theme names resolved against the vendored
mirror in `themes/`, rooted in mbadolato/iTerm2-Color-Schemes; the
upstream README gallery is the browser; `scripts/themes-sync.sh`
refreshes the mirror by hand). Templates resolve each
name at apply time via `scripts/theme.py` (chezmoi `output`),
parsed + derived from the mirror — no network or Ghostty/Herdr install
needed for apply. Herdr derives its native UI from the exact same terminal
palettes as Ghostty. Never hardcode a hex or theme name in a managed file —
render it from the resolver. The prompt, ttt theme, and Pi's TUI ride the
terminal's indexed slots, which the *viewing* terminal maps through its
own palette — pi's only hexes are the two live-derived tool tints, where
the fixed xterm cube has no honest match (a sparse custom theme whose
slots the author left out also falls back to role hexes — see `pi_vars`).
The smoke test checks role provenance, Pi's slot mapping, and Herdr's
palette parity with Ghostty. `chezmoi re-add` skips template-sourced files:
for Pi's settings writes, see [pi self-bumps](docs/developing.md#pi-self-bumps).

**Global skills: one selection, auto-discovery symlinks.** Clone our fork,
`brucepucci/skills`, into `~/gh/skills` before applying. Its root
`enabled-skills.json` lists relative skill directories. Every apply runs
`scripts/pi-skills.py` before writing files: validate the whole selection, then
reconcile checkout-owned symlinks in `~/.agents/skills/`. Pi auto-discovers that
shared directory; its settings contain no `skills` paths. Skill reads use the
same global policy as other reads. Deselection removes checkout-owned links
(including dangling links), never content.
Unrelated skills and locks are preserved; a conflicting unrelated name fails
without changing links. Invalid manifests, missing files, duplicate directories
or discovery names, and escaping/glob paths also fail before changes. `[]` removes
all checkout-owned links. Selection changes need apply + `/reload`; selected
content edits, including uncommitted edits, need only `/reload`. Other agents
using this shared directory see the same selection. Git synchronization stays
manual; `mattpocock/skills` is only a deliberately merged upstream for our fork.
Apply never downloads, copies, updates, or deletes skill content. Tier-1 uses a
disposable checkout and rejects npx; never fetch skills. See docs/pi.md for legacy
cleanup and stock Pi limitations, and docs/developing.md ("Maintain and update
the skills fork") for publishing.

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
