# dotfiles

A chezmoi-managed terminal setup for an **agent-first** workflow:
[`ttt`](https://github.com/eugenioenko/ttt) for editing, Git/delta and lazygit
for review, and one zsh shell shared by every terminal and SSH session.
Ghostty, tmux, and Herdr desktop/core keep that workflow portable. The
[pi](https://github.com/earendil-works/pi) coding agent uses GPT-6 Sol with high
reasoning through ChatGPT/Codex by default, with Z.ai's GLM as an alternative.

**Scope: a Mac, and only a Mac.** One install target — a Mac with Homebrew
and zsh. The one remote story is being SSH'd **into** the Mac: every
terminal and every SSH session reads the same `~/.zshrc`, and the prompt
and pi render in the *viewing* terminal's palette, so a client from any OS
looks right. Installing this on Linux or WSL is explicitly out of scope.

**A terminal environment, not a fleet provisioner.** This repo also owns the
shared outbound SSH address book, but applying it does not enable SSH servers,
grant access, or change firewall/router/Tailscale policy. Infrastructure
onboarding, security, recovery, and live verification belong in the separate
private [ssh-setup runbook](https://github.com/brucepucci/ssh-setup).
See [docs/ssh.md](docs/ssh.md) for the integration boundary.

New to the repo? Each tool has its own page in [docs/](docs/):

| Tool / area | Doc | What it covers |
|---|---|---|
| ttt | [docs/ttt.md](docs/ttt.md) | terminal-palette theme, local and SSH checks, migration from Neovim |
| zsh | [docs/zsh.md](docs/zsh.md) | the one-shell design, history, prompt, shell keybindings & aliases, clipboard helpers, the pi wrapper, secrets |
| Ghostty | [docs/ghostty.md](docs/ghostty.md) | the terminal — appearance, ssh terminfo auto-install, the font, themes generated from this repo's mirror |
| Colors | [docs/theming.md](docs/theming.md) | shared terminal and Pi palettes from one committed mirror |
| tmux + SSH | [docs/tmux.md](docs/tmux.md) | detachable sessions, the phone/SSH workflow, the managed config explained |
| SSH address book | [docs/ssh.md](docs/ssh.md) | shared Mac host aliases, local credentials, canonical host identities |
| Herdr | [docs/herdr.md](docs/herdr.md) | herdr-app desktop + herdr-core backend, native Pi status, legacy TUI migration |
| Git tooling | [docs/git.md](docs/git.md) | gitconfig, delta, lazygit, gh — the shell side |
| pi | [docs/pi.md](docs/pi.md) | the coding agent: settings, themes, the tmux wrapper, keys |
| Maintaining this repo | [docs/developing.md](docs/developing.md) | the developer guide: editing, testing, common tasks, rules |

## Why it looks like this

The decisions, so future-you doesn't have to re-derive them:

- **Review outside the editor.** Use Git/delta or standalone lazygit to
  read diffs and stage the hunks you want to commit. See [docs/git.md](docs/git.md).
- **One shell everywhere.** Every terminal and SSH session reads the same
  `~/.zshrc`; history is one shared file, merged live. A terminal is just
  a view; the shell doesn't change underneath it. oh-my-zsh and
  powerlevel10k are gone.
- **macOS only, no cross-platform machinery.** Anything that only makes
  sense on another OS doesn't belong here — that surface was removed once
  and shouldn't come back.
- **Editor defaults, terminal colors.** Homebrew supplies `ttt`. Dotfiles
  selects a theme that follows the viewing terminal. Plugins, language
  servers, keybindings, and other settings are left alone.
- **One palette for the managed surfaces.** Two theme names in
  `settings.toml` drive Ghostty, Herdr desktop, the prompt, diffs, and
  pi's TUI — resolved at apply time from a theme
  mirror committed inside this repo (rooted in iTerm2-Color-Schemes), so
  theme rendering needs no network and no Ghostty install. Surfaces that travel
  over SSH render in the terminal's indexed color slots so the *viewing*
  terminal decides. Managed files carry no hardcoded hex — the lone
  carve-out is pi's two live-derived tool tints, where the fixed xterm
  cube has no honest match. Herdr derives its native UI from the same
  terminal palettes as Ghostty; layout-local theme/color overrides can take
  precedence. See [docs/theming.md](docs/theming.md).
- **Secrets never enter the repo.** `~/.zsh/secrets.zsh` (unmanaged,
  listed in `.chezmoiignore`) holds the keys; pi's `auth.json` and session
  transcripts are unmanaged too.
- **tmux only for detachability.** Local windows are Ghostty's job; tmux
  exists so sessions survive disconnects and rejoin from anywhere — and
  `pi` wraps itself automatically outside [Herdr](docs/herdr.md). Herdr's
  desktop app uses core-owned terminals with a live Agents panel; Pi runs
  bare there so its native status reports reach core.

## New machine

On macOS. Order matters — see the notes.

```bash
# 0. Homebrew, if this machine has never had it
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 1. Tools and GitHub credentials (this private clone requires access).
brew install chezmoi gh
gh auth login            # choose HTTPS
gh auth setup-git        # installs the git credential helper
#    (for authenticated GitHub operations; apply re-provides the helper
#    from dot_gitconfig.tmpl afterwards, keychain-free)

# 2. Clone the repo (the color system reads this repo's own committed
#    theme mirror at apply time -- nothing needs to be installed first)
chezmoi init brucepucci

# 3. Trust only ttt's upstream formula, then install the tools.
brew tap eugenioenko/ttt
brew trust --formula eugenioenko/ttt/ttt
brew bundle --file="$(chezmoi source-path)/Brewfile"

# 4. Supply the local skill checkout before linking selected skills.
mkdir -p ~/gh
git clone https://github.com/brucepucci/skills.git ~/gh/skills
#    Its enabled-skills.json selects skill directories; [] selects none.
chezmoi apply

# 5. Optional secrets (never in git), for Z.ai and other tools:
cp ~/.zsh/secrets.example.zsh ~/.zsh/secrets.zsh
chmod 600 ~/.zsh/secrets.zsh
ttt ~/.zsh/secrets.zsh       # optional ZAI_API_KEY (https://z.ai), GITHUB_TOKEN, ...
#    pi's default ChatGPT/Codex provider is authenticated in pi with
#    `/login` -> choose ChatGPT/Codex. For the Z.ai alternative, set
#    ZAI_API_KEY or choose Z.ai in `/login`; gh uses its own hosts.yml.
```

Then open Ghostty and run `ttt` — or `pi` and use `/login` → ChatGPT/Codex
to authenticate the default provider. For Herdr, open the app and click
**Install it for me** in first-launch onboarding to install core, then
verify `hc --version`. The cask does not install core; ongoing app/core
updates use the vendor app's update UI. See [docs/herdr.md](docs/herdr.md).
Z.ai remains available by setting
`ZAI_API_KEY` or choosing Z.ai in `/login`. From here on, every change is
an edit in this repo plus `chezmoi apply`.

> **Step 1 is required.** This repo and `ssh-setup` are private. Authenticate
> a GitHub account with repo access using `gh auth login`, then configure Git's
> credential helper with `gh auth setup-git` before `chezmoi init` or pulling
> updates over HTTPS. Private visibility is not a secret store: keep credentials
> out of both repos.

> **Installation is separate from apply.** Run the Brewfile step to install
> the tools; apply never installs them. Pi's skills require the local checkout
> and `enabled-skills.json` from step 4; apply never fetches them.

> **Not using Ghostty?** The Nerd Font is installed by step 3, but only
> Ghostty picks it up automatically. In Terminal.app or iTerm2, set the
> font to JetBrainsMono Nerd Font by hand or icons — and the prompt's git
> branch mark — render as boxes. The shell itself needs nothing: every
> terminal reads the same `~/.zshrc`.

## What chezmoi manages

| Target | What it is | Doc |
|---|---|---|
| `~/.zshrc`, `~/.zprofile`, `~/.config/zsh/ps1.zsh` | The shell — every terminal, every SSH session | [zsh.md](docs/zsh.md) |
| `~/.config/ttt/settings.json` (`theme` only) + `themes/dotfiles.json` | ttt theme selection and an indexed theme that follows the terminal | [ttt.md](docs/ttt.md) |
| `~/.local/bin/ttt-editor` | Blocking ttt launcher for `EDITOR` and `VISUAL` | [ttt.md](docs/ttt.md) |
| `~/.config/ghostty/config` + `~/.config/ghostty/themes/` | The terminal's appearance + ssh terminfo auto-install — nothing shell-related; two theme files generated from the mirror | [ghostty.md](docs/ghostty.md) |
| `~/.tmux.conf` | Detachable sessions: pi's extended-keys, OSC 52 clipboard, truecolor | [tmux.md](docs/tmux.md) |
| `~/.ssh/hosts.conf` | Shared outbound aliases and canonical host-key names; no credentials or server authorization | [ssh.md](docs/ssh.md) |
| `~/.config/herdr-app/settings.json` + `themes/dotfiles-{light,dark}.json` | Herdr telemetry off, generated themes + appearance; four word keys patched on apply, other keys/core/runtime unmanaged | [herdr.md](docs/herdr.md) |
| `~/.gitconfig`, `~/.config/git/ignore` | Identity, delta pager, zdiff3 conflicts | [git.md](docs/git.md) |
| `~/.config/lazygit/config.yml` | delta as lazygit's diff renderer | [git.md](docs/git.md) |
| `~/.local/bin/delta-theme` | Appearance-aware delta wrapper | [git.md](docs/git.md) |
| `~/.pi/agent/settings.json`, `keybindings.json`, `themes/`, `extensions/` | pi's settings, word-editing bindings, generated themes, managed extensions, and permission-system policy | [pi.md](docs/pi.md) |

`chezmoi apply` also reads `~/gh/skills/enabled-skills.json` and creates selected
symlinks in **`~/.agents/skills/`**, which Pi auto-discovers (not `~/.skills/`).
The local [brucepucci/skills](https://github.com/brucepucci/skills) fork owns content
and selection; there is no cache or explicit Pi skill-path list. Apply removes
deselected links targeting this checkout while preserving unrelated skills and
locks. A conflicting unrelated name fails clearly rather than being overwritten.
It never downloads, copies, or deletes skill content. Edits need only `/reload`;
selection changes need apply, then `/reload`. `[]` removes all checkout-owned
links. Other agents using this shared directory see the same selection.
See [global skills](docs/pi.md#global-skills) for validation and migration.

**Migrating from Neovim:** install `ttt` before applying. Apply retires only
files shipped by the old editor setup; user-added files, runtime data, and
packages are retained. See [the editor upgrade guide](docs/ttt.md#upgrade-from-neovim).

**Migrating the old Herdr TUI:** only herdr-app + herdr-core remain supported.
Apply removes the legacy TUI config and Pi state reporter, preserving runtime
and core/app state; it does not stop daemons or uninstall packages. Finish old
sessions before manual stop/uninstall. See the
[deliberate migration steps](docs/herdr.md#migrate-from-the-legacy-tui).

**Upgrading an existing install:** the experimental chezmoi grilling copies,
vendored code review skill and package-update prompt extension are retired;
the chezmoi-runbook skill is
now project-local. `chezmoi apply` removes the retired global copies;
restart pi or run `/reload` to refresh existing sessions.
Other user skills and extensions are left alone. See
[pi's retired components](docs/pi.md#retired-components-upgrade-cleanup).

Repo-level files that are **never installed** (see `.chezmoiignore`):
this README, `AGENTS.md`, `Brewfile`, `scripts/`, `settings.toml`,
`docs/`, the theme mirror in `themes/`, `themes-local/` (hand-written
palette overrides the resolver reads first), `.agents/` (project-local agent
skills, skipped automatically as a literal dot-directory), `LICENSE`, and
root `GLOSSARY.md` / `GLOSSARY-MAP.md` when created by project skill workflows.

Not managed, on purpose: `~/.zsh_history` and `.zcompdump*` (private and
generated), `~/.zsh/secrets.zsh` (API keys — a secret), everything in
`~/.ssh/` except `hosts.conf`,
`~/.config/gh/hosts.yml` (auth token), and on the pi side
`~/.pi/agent/auth.json` (provider credentials from `/login`),
`~/.pi/agent/sessions/` (transcripts), and `~/.pi/agent/models-store.json`
(a catalog cache pi refetches itself). The separate `~/gh/skills` checkout owns
skill content and selection; chezmoi manages only its symlinks in
`~/.agents/skills/`. Unrelated skills and runtime locks remain unmanaged.

## Changing the settings

Four settings in [settings.toml](settings.toml), right at the repo root —
no hex, no per-app themes:

```toml
theme = "system"                   # "system" | "light" | "dark"
light_theme = "Paper Crane"
dark_theme = "Paper Crane: Midnight Ink"
tmux_wrap = "on"                   # "on" | "off": pi in detachable tmux sessions?
```

`light_theme`/`dark_theme` are theme names resolved against the mirror
committed in `themes/` (browse the gallery in
[iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes)'
README); `theme` picks follow-the-OS vs pinned; `tmux_wrap` is the
one behavior knob. Edit, `chezmoi diff && chezmoi apply`, and the themed
surfaces follow, including Herdr's default main layout; layout theme/color
overrides can take precedence. See [docs/theming.md](docs/theming.md) for
what renders where. Palettes live in this repo, so theme rendering needs
neither network nor installed Ghostty/Herdr. Skill linking uses Python 3
and the existing local checkout; apply never invokes npx or fetches skills.

## Editing this config

**Edit in the source repo, never in `$HOME`.** The target is a build
artifact; hand-editing it means the next `chezmoi apply` overwrites your
work.

```zsh
chezmoi cd                  # -> ~/.local/share/chezmoi
"$EDITOR" dot_zshrc.tmpl
chezmoi diff                # review
chezmoi apply               # install
```

Repo-level files (`README.md`, `AGENTS.md`, `docs/`, `Brewfile`,
`settings.toml`) are chezmoi-ignored and never install — edit and commit,
nothing to apply. (`settings.toml` is still *read* at apply time — it
renders every surface.)

The test pyramid, color-system rules, and rollback are in
[docs/developing.md](docs/developing.md), the maintainer's guide.

## Picking up from another device (SSH)

The Mac is a server for your working sessions. pi conversations are
already detachable. **From a terminal tab** (the default path), typing
`pi` starts a new conversation in its own named tmux session:

```bash
cd code/chezmoi
pi                   # new tmux session "chezmoi" (hint printed), pi inside
# ... work; leave by closing the terminal or Ctrl-b d — the session lives on
tmux a -t chezmoi    # rejoin from ANY terminal: desk, laptop, phone over SSH
```

The session dies when pi exits, so `tmux ls` lists exactly the live
conversations. Anything that isn't pi — ttt, a dev server — wraps by
hand: `tmux new -s work` … `tmux attach -t work`.

**Or use [Herdr desktop/core](docs/herdr.md):** open an app terminal and
type `pi` — it runs bare, and native status reports feed the Agents panel.
Closing the app leaves core terminals running; reboot recovery restores
kept shells, not agents. The desktop app is not an SSH TUI: from another
device use tmux outside the app, or `hc attach <terminal-id>` from a shell
on the Mac. Pick one persistence layer per conversation, not both layered.

Why this works from anywhere: the SSH session reads the same `~/.zshrc`
as the desk terminal (same history, same prompt), and the prompt and pi's
TUI render in the *viewing* terminal's palette — SSH
from a light-mode phone and everything renders light, automatically,
because the terminal in your hand decides. The pi wrapper even probes the
connecting terminal for its light/dark side before creating the session,
because pi's own detection can't see through the tmux layer.

Getting in: enable **Remote Login** (System Settings → General → Sharing);
use Blink Shell or Termius on the phone; put both ends on
[Tailscale](https://tailscale.com) when away from home — **never expose
port 22 to the internet**; keep the Mac awake with `caffeinate -dims`
(a sleeping Mac refuses SSH). Forgot to start under tmux? Every pi
conversation auto-saves — `pi -c` resumes the latest from any machine.
See [docs/tmux.md](docs/tmux.md) for the full handoff walkthrough and
troubleshooting.

## Quick reference

| Action | How |
|---|---|
| Apply config changes | `chezmoi diff && chezmoi apply` |
| Run the test suite | `scripts/smoke-test.sh` |
| Change the shared palettes | edit `settings.toml` → `chezmoi apply` |
| Edit a file / open a project | `ttt <file>` / `ttt .` |
| List / rejoin pi conversations (from a terminal tab) | `tmux ls` / `tmux a -t <name>` |
| Herdr desktop / core terminal attach | Open Herdr / `hc attach <terminal-id>` — see [docs/herdr.md](docs/herdr.md) |
| Resume last pi conversation | `pi -c` |
| The maintainer's guide | [docs/developing.md](docs/developing.md) |

## Maintenance

To ask pi to run the verification runbook, start it in this repo, grant
project trust, and use
`/skill:chezmoi-runbook`. The skill lives in `.agents/skills/chezmoi-runbook/`
and is unavailable in unrelated projects; it points to AGENTS.md and
[docs/developing.md](docs/developing.md) without duplicating their commands.

### After updating things

- **ttt** — `brew upgrade eugenioenko/ttt/ttt`, then repeat the
  [editor checks](docs/ttt.md#verify) if behavior changes.
- **pi** — unpinned Homebrew formula; `brew upgrade pi-coding-agent` lands
  the latest (plus its model catalogs). Never `pi update` for the binary —
  it lives in a brew-owned keg, the formula turns pi's own version check
  off, and the shell wrapper requires an explicit package/model target
  before `pi update` passes through: bare, `self`/`pi`,
  `--self`/`--force`/`--all`, targetless trust flags (`-a`, `--approve`,
  …), empty positionals, and any unlisted flag all refuse — default-deny.
  Its npm
  packages — the `packages` entries in
  [docs/pi.md](docs/pi.md#packages-npm-extensions) — update separately:
  `pi update --extensions` moves all unpinned specs,
  `pi update npm:@gotgenes/pi-permission-system` one; those fall through
  the wrapper. Run from `$HOME` to update only user-scope packages, then
  restart pi to load changed code. This setup no longer checks for package
  updates or provides `/update-pi-packages`; updates are manual.
  Pin `@<version>` to freeze a package.
  Its `lastChangelogVersion` self-bump shows as one
  drifting field in `chezmoi diff` — harmless. Model defaults saved via
  `/model` + Ctrl+S must be folded into the template by hand:
  [docs/developing.md](docs/developing.md#pi-self-bumps).
- **Global skills** — edit selected skills in `~/gh/skills`, then `/reload` in
  Pi. Edit that checkout's `enabled-skills.json` to change selection, then
  `chezmoi apply` and `/reload`. Keep the fork synchronized with Git yourself;
  apply never pulls or copies content. For deliberate upstream merges, follow
  [the fork maintenance workflow](docs/developing.md#maintain-and-update-the-skills-fork).
  See [the skill guide](docs/pi.md#global-skills) for validation and legacy cleanup.
- **Themes** — the mirror in `themes/` is a snapshot: upstream
  iTerm2-Color-Schemes keeps adding schemes, and they work the moment you
  run `scripts/themes-sync.sh` and type their name in `settings.toml`.
  Re-run `chezmoi apply` so every surface re-renders. Hand-tuning a
  palette? Never edit `themes/` (sync replaces it wholesale) — drop a
  same-named file in `themes-local/` and the resolver reads it first.
- **Herdr** — Homebrew installs `herdr-app`; first-launch onboarding installs
  core. Use the vendor app/core update UI thereafter. Its auto-updating cask
  is normally skipped by bulk `brew upgrade`. See [docs/herdr.md](docs/herdr.md).
- **Homebrew** — `brew bundle --file="$(chezmoi source-path)/Brewfile"`
  reinstalls anything an OS migration dropped; `brew bundle check` (same
  file) reports drift; `brew upgrade` for the rest.

### As needed

- **Big behavioral change coming?** Tier-2 it first: a disposable macOS
  VM via tart, run the new-machine steps inside —
  [docs/developing.md](docs/developing.md)'s test pyramid.
- **Rotated keys** in `~/.zsh/secrets.zsh`? Panes inherit the tmux
  *server's* environment, snapshotted at server start: `tmux kill-server`
  (ends live conversations), then start fresh.
- **chezmoi behaving oddly?** `chezmoi doctor`.

Rollback paths are in the next section; the full task runbooks live in
[docs/developing.md](docs/developing.md).

## Rollback

Revert the relevant change in this source checkout, review `chezmoi diff`,
and apply the restored source. Package installation and removal are separate
from chezmoi.
