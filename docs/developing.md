# Developing this repo

The maintainer's guide: how to change things, how to verify, and the
rules that keep the whole thing coherent. Written to be re-readable after
a long absence — err on the side of re-explaining. If you're looking for
*what* is managed rather than *how to maintain it*, start at the
[README](../README.md) and the per-tool docs.

`AGENTS.md` at the repo root is the condensed version of this file's
rules, written for coding agents (pi, Claude Code, anything that reads the
cross-agent convention). The two should not drift apart; update both.

## The golden rules

1. **The source of truth is this repo.** Files managed under `$HOME` are
   build artifacts. Edit the source, then `chezmoi apply` when ready.
2. **macOS only.** One install target: a Mac with Homebrew and zsh. The
   one remote story is being SSH'd *into* the Mac. No cross-platform
   branches, no Linux CI, no distro caveats — if a change only makes sense
   on another OS, it doesn't belong here.
3. **Homebrew where available.** Install [ttt](ttt.md) from its
   upstream formula. Herdr desktop uses the `herdr-app` cask; core requires
   the app's explicit first-launch **Install it for me** step. Ongoing
   app/core updates use the vendor UI. Apply never installs packages or
   backends. See [herdr.md](herdr.md).
4. **Colors: render from the resolver.** Keep literal hex and theme names
   out of managed files. See [theming.md](theming.md) for the smoke guard.
5. **Secrets never go in this repo.** They live in `~/.zsh/secrets.zsh`.
6. **Terminal environment, not fleet provisioning.** This repo owns shared
    outbound SSH aliases and offline config tests. The private
    [ssh-setup runbook](https://github.com/brucepucci/ssh-setup) owns infrastructure
    onboarding, network/security expectations, recovery, and live verification
    records. Do not duplicate those procedures here or make apply enable servers,
    grant access, distribute credentials, or change firewall/router/tailnet policy.
    See [ssh.md](ssh.md) for the integration boundary; apply must not depend on
    the private repo.

## The daily loop

```zsh
chezmoi cd                 # -> ~/.local/share/chezmoi (this repo)
"$EDITOR" dot_zshrc.tmpl   # or another source file
scripts/smoke-test.sh      # verify every change in a scratch home
chezmoi diff               # review what apply would change
chezmoi apply              # install when intended
```

`chezmoi doctor` diagnoses chezmoi itself when something's odd;
`chezmoi managed` lists what's tracked. `chezmoi cd` uses the configured
source (normally `~/.local/share/chezmoi`), not necessarily your current
checkout. For a separate checkout such as `/Users/bp/gh/dotfiles`, use
`chezmoi --source=/Users/bp/gh/dotfiles diff` and the matching `apply`;
run its local scripts from that checkout. No global source change is needed.

## chezmoi source naming (the part that bites)

- `dot_foo` → `~/.foo`. Any dotfile **nested inside a managed directory**
  must use the prefix — chezmoi silently skips source entries starting
  with a literal `.` (this is why
  `private_dot_config/zsh-ghostty/dot_zshenv` is spelled that way).
- `private_foo` → mode-0700 `~/.foo`. `private_dot_config` exists because
  `~/.config` is 0700; chezmoi preserves that.
- `executable_foo` → the target gets the executable bit
  (`dot_local/bin/executable_delta-theme.tmpl` → `~/.local/bin/delta-theme`).
- `foo.tmpl` → rendered through the template engine at apply time;
  everything else is copied verbatim.
- **`.chezmoiignore` is NOT gitignore**: patterns match the *target* path,
  anchored at the destination root, doublestar style. `README.md` there
  means `~/README.md`, and `docs/` means `~/docs` — that's why the repo's
  own docs folder never lands in `$HOME`. Files never added via
  `chezmoi add` don't need entries; the ignore list exists so an
  accidental `chezmoi add ~` can't sweep in secrets, history, and pi
  transcripts (all listed there).
- `.chezmoidata`/`.chezmoiignore` aside, no settings travel through
  chezmoi's data machinery: templates call
  `scripts/theme.py` via the `output` function instead, which is
  why `settings.toml` can sit at the repo root, editable, and never be
  installed.

## Verifying changes: the test pyramid

**Tier 1 — `scripts/smoke-test.sh` (no VM, runs in CI on every push
and PR).** Applies the repo into a pristine throwaway HOME and exercises
the result the way real sessions do. It covers:

- from-scratch apply; fresh login-shell behavior (prompt, shared HISTFILE,
  brew PATH, aliases); single-executable `EDITOR`/`VISUAL` for blocking `ttt`
  (including filenames with spaces), with the Vim fallback; ttt's indexed
  theme selection without rewriting other preferences or replacing symlinks
  (including `~/.config`); exact Neovim cleanup without
  touching user files or runtime
- the clipboard helpers (`clipcopy`/`clippaste`) — byte-exact round-trip
  through fake pbcopy/pbpaste shims, with the usage-error, directory,
  multi-argument, missing-file, and `--help` branches all exercised
- the legacy ZDOTDIR guard repairing a pre-unification Ghostty window
- the SSH prompt segment; history shared across shells
- the shared Mac SSH address book: installed file permissions, aliases,
  destination users, canonical host-key names, and daily/emergency identity
  separation (offline `ssh -G` checks, no credentials or network required);
  recursive and explicit imports reject custom-named private keys and nested
  backups while still managing only `hosts.conf` (disposable test key)
- secrets staying out; Ghostty config containing no shell settings but
  carrying the ssh-terminfo features line (see [ghostty.md](ghostty.md))
- the prompt's git-marker spacing and blank-line rules
- light/dark mode wiring (Ghostty theme line and the delta-theme wrapper
  exercised with fake `defaults`/`delta` shims)
- the color system end to end (names resolve from the committed mirror,
  no orphan hexes, roles verbatim, pi rides the indexed slots)
- the tmux config's shape (extended keys, clipboard, truecolor — file
  shape only, no tmux binary needed)
- the pi→tmux wrapper with fake tmux+pi shims (creates named sessions,
  never attaches, probe fallbacks, all the fall-through guards — including
  bare pi inside Herdr desktop/core terminals (nonempty `HC_TERMINAL_ID`),
  even under `PI_TMUX_WRAP=force`; an empty marker still wraps, bypass
  preserves pi arguments, and legacy `HERDR_ENV` no longer bypasses)
- Herdr desktop migration: the Brewfile selects cask `herdr-app`, not the
  legacy formula; no `herdr()` wrapper remains; fresh and upgrade applies
  render telemetry off and app appearance/theme selection, remove the exact
  legacy config/Pi reporter, and preserve unrelated app keys, runtime/layout
  state, themes, and core configuration. The after-apply hook owns only four
  word-editing shortcuts in an existing app keys file; tests cover deferred
  first launch, dry-run, idempotence, invalid JSON, permissions, and Pi's real
  keybinding resolver when installed. Pi's keybindings file is managed.
  Imports allowlist only settings and the two generated themes, never the
  app keys file or whole themes directory.
- Herdr theme rendering: system mode plus both pins; exact background,
  foreground, cursor, selection background, and ANSI 0–15 parity with
  Ghostty; custom/sparse themes and theme-swap regeneration.
  Offline tests do not prove interactive core onboarding or live OSC 7501
  reporting; verify those manually in the app
- `tmux_wrap` on/off rendering (second apply against a flipped settings
  file via `DOTFILES_SETTINGS_FILE`)
- the shell integrations' shape (fzf/autosuggestions/syntax-highlighting
  source after compinit; ghost text is indexed color 8;
  zsh-syntax-highlighting sourced LAST)
- sparse custom themes emitting role hexes; pinned-theme mode rendering
  `PI_THEME_PINNED`
- the project-local chezmoi-runbook skill: valid frontmatter, working links
  to AGENTS.md's verification section and this maintainer guide,
  no duplicated command blocks, and no installation under HOME; when pi is
  installed, its resource loader proves discovery from the repo and its
  subdirectories, exclusion in unrelated projects, and project-trust gating
- local skill selection: a disposable checkout proves auto-discovery symlinks,
  additions/removals/renames, dangling-link cleanup, live edits, empty selection,
  cache-settings migration, dry-run safety, and failure-before-mutation for invalid
  inputs or unrelated-name collisions; unrelated skills and locks survive, public
  Git/npx calls are rejected, and no payloads are copied;
  Pi's real resource loader checks collision-free selected/unselected global
  discovery alongside the local runbook
- the Pi approval policy: installed JSON is checked against the plain source.
  With Pi and the permission extension installed locally, fixture calls cover
  local and outside reads, skill symlinks, credential denials under both HOME
  spellings, ordinary Git inspection, and prompts for writes, deletes, and
  literal shell output redirects. No tool bodies or model requests run.
- retirement of the experimental global grilling copies, former global
  runbook skill, code review skill, and
  package-update prompt extension: apply removes installed copies on upgrades
  without touching unrelated user skills or extensions or the local runbook
- the provider-usage pi extension: installed into the scratch HOME, with
  its unit harness (`scripts/test-provider-usage.mjs`, jiti-loaded like
  pi loads it) covering the row format through pi's own status
  sanitizer, quota-window parsing, and the fetch/lifecycle behavior
- the title-screen pi extension: same treatment
  (`scripts/test-title-screen.mjs`) — art geometry (small fixed indent,
  compact narrow fallback, width independence, the section-header role),
  caption variants pi can actually produce, re-install on every
  session_start reason (pi resets extension UI on each rebind), and the
  tui-only command guards — plus the orphan-hex scan now covers both pi
  extensions (no hardcoded colors)

CI runs tier 1 on `macos-latest` with no Ghostty installed — the theme
mirror is committed in the repo, so a green run
there is the standing proof that apply needs no Ghostty. (The resolver's
palette input is the mirror and nothing else — tier 1 guards that
behaviorally by resolving with themes/ absent — but the runner still has
network, so "the theme resolver reads no network" is a property of the code,
not something CI enforces. Skill configuration reads only a disposable local
checkout; public Git and npx invocations fail the test.)

**Tier 2 — a real macOS VM, for big changes** (new-machine runs, GUI apps,
`brew bundle` itself):

```bash
brew install tart
tart clone ghcr.io/cirruslabs/macos-sequoia:latest dotfiles-test
tart run dotfiles-test             # Cirrus images ship ssh admin/admin
ssh admin@$(tart ip dotfiles-test) # run the README's new-machine steps inside
tart delete dotfiles-test
```

**Manual editor checks** — for changes to the editor install or shell
selection, use the [local and SSH checks](ttt.md#verify). The smoke test
uses PATH fixtures and does not exercise a live editor or SSH connection.

## Common tasks

### Add a dependency
Add it to `Brewfile` under the right section with a comment. The Brewfile
is documentation as much as machinery — someone (you, later) should be
able to read why each line exists.

### Herdr desktop/core changes

Use [herdr.md](herdr.md) for installation and legacy TUI migration. Manage
`~/.config/herdr-app/settings.json` (telemetry off + appearance/theme pair)
and exactly `themes/dotfiles-{light,dark}.json`. Both native themes use the
same resolved terminal palettes as Ghostty, with Herdr deriving the UI.
`settings.toml` remains the single appearance input. Keep app keys, other
themes, core config, and runtime/layout state unmanaged; never allowlist the
whole themes directory. GUI preference writes are replaced by apply; fold
preferences worth keeping into the template deliberately. Layout-local
theme/color overrides can take precedence: use the default main layout to
follow repo themes, preserving geometry and runtime state. Core's default
login shell is sufficient. Pi 1.5 reports OSC 7501 natively; tmux
blocks its handshake and reports, so nonempty `HC_TERMINAL_ID` bypasses
wrapping even under `PI_TMUX_WRAP=force`. No legacy state extension is needed.

Migration stops the old daemon only after the user has checked and finished
live sessions, then explicitly uninstalls the old formula. Apply only removes
`~/.config/herdr/config.toml` and the legacy Pi reporter; it never stops
services, uninstalls software, or deletes runtime directories. App closing
leaves core terminals alive; reboot recovery restores kept shells, not agents.

### Change how things look
Edit `settings.toml` at the repo root (theme names are the file names of
the committed mirror in `themes/` — browse
[iTerm2-Color-Schemes](https://github.com/mbadolato/iTerm2-Color-Schemes)'
README gallery; `scripts/themes-sync.sh` refreshes the mirror), then
`chezmoi diff && chezmoi apply`. Never edit a generated
file — theming.md lists which files are artifacts.

### Add a secret
Add a variable to `~/.zsh/secrets.zsh` (unmanaged; template:
`private_dot_zsh/secrets.example.zsh`, so update the example with a
placeholder). Nothing else — `~/.zshrc` already sources the file. Rotate
the real file on every machine. Note the tmux gotcha: panes inherit the
tmux *server's* environment, so after rotating keys run
`tmux kill-server` (ends live conversations) and start fresh.

### pi self-bumps
pi rewrites `~/.pi/agent/settings.json` (`lastChangelogVersion`, and
whatever you saved via `/model` + Ctrl+S). The file is template-sourced,
so `chezmoi re-add` **skips** it — fold changes in by hand:

```zsh
chezmoi cd
"$EDITOR" dot_pi/agent/settings.json.tmpl   # port defaultModel etc.
chezmoi diff && chezmoi apply
```

### Change the Pi approval policy

Edit `dot_pi/agent/extensions/private_pi-permission-system/config.json`, the
only policy file we maintain, and keep [the approval defaults](pi.md#approval-defaults)
in step. Keep credential denials in both `path_read` and `path_write`, after
`path_write`'s `*` fallback. Add a regression case in
`scripts/test-pi-permissions.mjs` when changing the boundary.

Run `scripts/smoke-test.sh` with the permission extension installed to check
behavior (the test reports a skip if the package is missing; it never installs
it). Rerun this check after updating the extension. Preview the managed change
before applying it:

```sh
chezmoi --source="$PWD" diff ~/.pi/agent/extensions/pi-permission-system/config.json
```

After review, apply with the same chezmoi source, then `/reload` Pi. Check for
configuration warnings. Use a scratch checkout to confirm a file read is quiet
and an edit prompts; decline the edit if you're only testing. The offline test
distinguishes headless asks from hard denials; it doesn't drive the TUI.

### Edit shell config
Edit `dot_zshrc.tmpl` / `dot_zprofile` / `ps1.zsh`, apply, and run the
smoke test (it asserts the structural invariants: integrations after
compinit, syntax-highlighting last, indexed colors). New interactive-shell
windows pick it up; existing ones need a restart.

### Change the global skill selection

The skills checkout at `~/gh/skills` owns both content and selection. Edit its
root `enabled-skills.json`, a JSON array of relative skill-directory paths. It
starts with the original 27 skills, explicitly listed, and may be reduced to `[]`.
Run `chezmoi apply`, then `/reload` in Pi. Add/rename/delete paths deliberately;
a deleted directory still listed is an error, not automatic deselection.

`run_before_90-skill-links.sh.tmpl` runs `scripts/pi-skills.py` on every apply,
using the destination HOME (not the process HOME). It validates the entire manifest
and destination before reconciling symlinks in `~/.agents/skills/`. Pi discovers
that shared directory automatically; its settings have no `skills` list. Each
link uses the selected directory's basename and points into the checkout.
Missing checkout/manifest/files, escaping or glob
paths, duplicate directories, hidden or duplicate discovery names
(case-insensitive), and unrelated-name collisions fail before changing any links
or managed files. Discovery parents must be real
directories, not symlinks. Pi remains responsible for skill frontmatter validation.

Ownership is the symlink target: only links pointing inside `~/gh/skills` are
updated or removed, including dangling links after source deletion. Real skill
directories, foreign symlinks, and CLI locks stay untouched. `[]` removes all
checkout-owned links, not source content. Other agents using this shared
directory see the same selection. `chezmoi diff`/`--dry-run` won't run the link
hook; a successful apply reports changed link names.

Editing selected content or supporting files, even without committing, requires
only `/reload`; apply is needed only when selection changes. Apply never clones,
pulls, downloads, copies, or deletes skill content. Git synchronization stays
manual, and no payload, copied selection, cache, hash, or runtime lock lives in
dotfiles. See [pi.md](pi.md#global-skills) for migration and stock Pi limitations.

The smoke test supplies tiny local checkout fixtures for each destination HOME,
rejects public Git/npx calls, and checks selection changes, preservation and failures through apply
plus Pi's real resource loader. It must never fetch from the skills repo or depend
on the developer's checkout.

### Maintain and update the skills fork

Pi reads `~/gh/skills` directly, so local edits are live on `/reload`. Publishing
makes them available to your other machines; it is not required for this Mac to
use them. Follow the fork's agent/contribution guidance and verify before pushing.
Neither apply nor Pi synchronizes the checkout. `mattpocock/skills` is only the
fork's upstream, not an installation source.

To incorporate upstream updates, use a clean checkout and reviewed integration
branch, not a force-sync that discards fork-only commits:

```bash
# In a clean checkout of brucepucci/skills, not this dotfiles repo:
git remote -v
# Verify origin is brucepucci/skills. If upstream is absent, add it once:
git remote add upstream https://github.com/mattpocock/skills.git
# If upstream already exists, verify its URL instead of adding it again.
git fetch origin
git switch main
git pull --ff-only origin main
git fetch upstream
git switch -c sync-upstream-YYYY-MM-DD  # choose a unique branch name
git merge upstream/main
```

Resolve conflicts while preserving intentional customizations, especially the
code-review workflow. Review the entire incoming diff, not only conflicts:
automatic merges can still change behavior. Check skill names/paths, instructions,
and source links; update fork docs and run its checks and applicable acceptance
scenarios. Commit resolutions as needed, then push the integration branch to
**your fork** and merge it into the fork's default branch after review. Do not
use `gh repo sync --force` or reset the fork to upstream. Preserve and reconcile
`enabled-skills.json` when skills are renamed or removed. To use published changes
on another Mac, synchronize its `~/gh/skills` checkout manually, then `/reload` in
Pi; run `chezmoi apply` first if the selection changed. The Skills CLI and
`pi update --extensions` do not manage this checkout.

### Project skill setup

`docs/agents/` is this repository's reviewed setup for the engineering skills:
GitHub Issues inferred from the current repository's remote, the five default
triage labels, and a single-context root `GLOSSARY.md` plus `docs/adr/` layout.
AGENTS.md links to these local conventions. They are not global defaults or
installed into HOME; other projects run `/skill:setup-matt-pocock-skills`
independently. Apply links selected global skills but never creates
issues or labels or runs project setup. The glossary and ADRs are created
lazily; root glossary files are explicitly ignored by chezmoi, like docs/.

### Edit the runbook / the project-local skill
The verification commands live in AGENTS.md ("Verifying a change");
task-specific guidance lives here. Edit those
sources directly. `.agents/skills/chezmoi-runbook/SKILL.md` is a committed,
project-local entry point linking to them, not a generated or installed file.
Do not duplicate commands in the skill. If headings or paths change, update
its links too; the smoke test validates their targets and the frontmatter.

Start pi in this repo and grant project trust to discover
`/skill:chezmoi-runbook` (also available when starting in a repo subdirectory).
Use `/reload` after editing it in an existing trusted session. It is not
available in unrelated projects. AGENTS.md's verification requirements still
apply when the skill is not loaded or project trust is declined.

The literal `.agents/` directory is automatically skipped by chezmoi;
`chezmoi apply` only removes the former global runbook from
`~/.pi/agent/skills/chezmoi-runbook/` via `.chezmoiremove`. No generation step
or installation is needed for the local skill.

### Keep the docs honest
Repo docs (`docs/`) are ignored by chezmoi. When behavior changes, update
its tool guide and any affected verification steps.

## The color system, contributor edition

The one-look-everywhere property is enforced, not hoped for. For details
see [theming.md](theming.md). Contributor-facing summary:

- `settings.toml` is the only appearance input; `scripts/theme.py`
  resolves names against the committed mirror in `themes/` at apply time
  (rooted in iTerm2-Color-Schemes, refreshed by
  `scripts/themes-sync.sh`) — no network, no Ghostty install needed.
  New themes work by syncing the mirror and typing their name.
- Herdr desktop themes map the same resolved background, foreground,
  cursor, selection background, and ANSI 0–15 as Ghostty; Herdr derives its
  UI from them. System mode omits `appearance` for live OS following;
  pinned modes set it explicitly. No independent palette/theme input.
- New SSH-facing surfaces follow the SSH rule: render in terminal-indexed colors
  (0–15) so the *viewing* terminal resolves them; the xterm cube (16–255)
  only for shades every terminal renders identically; live hexes only
  where the cube has no honest match (and the smoke test must learn about
  them).
- The smoke test's color-system step is the drift guard. If you add a
  rendered surface, extend it.

## Rollback

Revert the source change, review `chezmoi diff`, then apply. Treat a package
rollback separately from a config rollback.

## The repo's own workflow

Changes go through branches and PRs — this repo is its own best customer:

```bash
chezmoi cd
git checkout -b <topic>
# ... change, apply, smoke-test ...
git add -p && git commit
git push -u origin <topic>
gh pr create --fill
```

pi does the heavy lifting inside a wrapped session (see [pi.md](pi.md));
the review loop it built this repo for applies to the repo itself: stage
the hunks you're keeping, read the diff, then merge. CI must be green —
it's the same tier-1 smoke test you ran locally.
