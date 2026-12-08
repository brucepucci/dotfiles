# pi — the coding agent

[`pi`](https://github.com/earendil-works/pi) is the terminal coding agent
this whole setup orbits: an agent you converse with in the terminal, which
reads files, runs commands, and edits code. By default it runs GPT-6.1 Terra
with medium reasoning through ChatGPT/Codex. The scoped models and their
reasoning levels are listed below. Run Pi in one split, with
[ttt](ttt.md) or [Git/lazygit](git.md) in another for editing or review.

The pieces, kept deliberately separate:

| Piece | Where it lives | Managed? |
|---|---|---|
| The binary | Homebrew: `pi-coding-agent` (in the Brewfile; the formula wraps the npm package in its own keg and pulls `node`) | installed, not configured, by this repo |
| Settings + themes | `dot_pi/agent/` → `~/.pi/agent/settings.json`, `~/.pi/agent/themes/dotfiles-{light,dark}.json` | **yes — chezmoi templates** |
| Word-editing bindings | `dot_pi/agent/keybindings.json` → `~/.pi/agent/keybindings.json` | **yes — plain static file** |
| Personal skills | `dot_agents/skills/` → `~/.agents/skills/` | **yes — plain files, explicit commands only** |
| The chezmoi-runbook skill | `.agents/skills/chezmoi-runbook/SKILL.md` (`/skill:chezmoi-runbook`) | **repo-local only — never installed to HOME** |
| The provider-usage extension | `dot_pi/agent/extensions/provider-usage.ts` → `~/.pi/agent/extensions/provider-usage.ts` | **yes — plain static file** |
| The title-screen extension | `dot_pi/agent/extensions/title-screen.ts` → `~/.pi/agent/extensions/title-screen.ts` | **yes — plain static file** |
| The permission-system package | `"packages"` in `dot_pi/agent/settings.json.tmpl` + `dot_pi/agent/extensions/private_pi-permission-system/config.json` | **yes — package entry and plain policy file** |
| Subagents and Ponytail packages | `"packages"` in `dot_pi/agent/settings.json.tmpl` | **yes — entries only; npm payloads unmanaged** |
| Provider credentials | ChatGPT/Codex (default) via `/login`; Z.ai as an alternative via `ZAI_API_KEY` in `~/.zsh/secrets.zsh` or `/login` | **no — credentials are secrets, never in the repo** |

## Launch and updates

`pi` runs directly in the current terminal and uses its own light/dark
selection. For a process that survives disconnects, start Pi inside a
[manual tmux session](tmux.md) or a [Herdr core terminal](herdr.md).

The shell function only guards `pi update`: Homebrew owns the binary, so
use `brew upgrade pi-coding-agent` to update Pi itself. The function allows
explicit package or model-catalog targets (`--extensions`, `--models`,
`--extension <source>`, or a package spec) and rejects self-update forms,
targetless runs, and unlisted flags.

## settings.json (managed)

```json
{
  "defaultProvider": "openai-codex",
  "defaultModel": "gpt-6.1-terra",
  "defaultThinkingLevel": "medium",
  "enabledModels": [
    "openai-codex/gpt-6-luna:max",
    "openai-codex/gpt-6.1-terra:medium",
    "openai-codex/gpt-6.2-sol:high",
    "openai-codex/gpt-6.2-astra:high"
  ],
  "theme": "dotfiles-light/dotfiles-dark",
  "packages": [
    "npm:@gotgenes/pi-permission-system",
    "npm:@tintinweb/pi-subagents",
    "npm:@dietrichgebert/ponytail"
  ]
}
```

- `theme` renders the generated pair (`dotfiles-light/dotfiles-dark`) when
  the mode is `system`, or the single matching theme when pinned. The
  names are stable across theme swaps — changing `light_theme` in
  `settings.toml` re-*generates* the same two filenames.
- `lastChangelogVersion` is pi's own bookkeeping — it bumps itself on
  updates, so `chezmoi diff` shows that one field drifting after an
  upgrade. Harmless, like a lockfile drift. Because the file is
  template-sourced, `chezmoi re-add` skips it: after changing defaults via
  `/model`, fold them into `dot_pi/agent/settings.json.tmpl` by hand (see
  [developing.md](developing.md#pi-self-bumps)).

## Packages (npm extensions)

`packages` in `settings.json` carries npm-installed extensions:

- **`@gotgenes/pi-permission-system`** — permission gates over tool, bash,
  path, MCP, and skill access (`allow` / `ask` / `deny`; `path` rules cut
  across every tool and bash at once, so a deny can't be overridden by a
  per-tool allow). Unpinned, so `pi update --extensions` moves it — pin
  with `npm:@gotgenes/pi-permission-system@<version>` to freeze it.

- **`@tintinweb/pi-subagents`** — Claude Code-style child Pi sessions via
  the `Agent` tool, with foreground/background runs and built-in
  general-purpose, Explore, and Plan agents. Uses the package's defaults;
  no custom agent configuration is managed here. Unpinned, like the
  permission system; update with `pi update --extensions`. After restarting
  Pi, `/agents` opens agent management and settings.

- **[`@dietrichgebert/ponytail`](https://github.com/DietrichGebert/ponytail)** —
  coding guidance and review/audit commands. Active by default in `full`
  mode; use `/ponytail status` to check it or `/ponytail off` to disable it
  for the current session. Unpinned, like the other npm packages.

For the permission system, three distinct pieces, only two of them managed:

| Piece | Where | Managed? |
|---|---|---|
| The settings entry | `"packages"` in `dot_pi/agent/settings.json.tmpl` | **yes** |
| The policy config | `~/.pi/agent/extensions/pi-permission-system/config.json`, source `dot_pi/agent/extensions/private_pi-permission-system/config.json` | **yes — copied as-is** |
| The package payload | `~/.pi/agent/npm/…`, installed by `pi install npm:@gotgenes/pi-permission-system` | **no — npm's tree, ignored** |

### Approval defaults

Edit the [global policy file](../dot_pi/agent/extensions/private_pi-permission-system/config.json)
for lasting changes. The `$schema` entry helps editors that support JSON
schemas offer completion and validation; it does not change Pi's policy.

| Action | Default |
|---|---|
| Read, search, or list local files inside or outside the project, including skills and supporting files | Allow, except protected paths. Reading a skill does not approve its commands. |
| Common shell readers and ordinary Git inspection (`git status`, `git diff`, `git log`) | Allow the forms listed in the policy. Other commands ask. |
| Create, edit, or delete files; redirect shell output to a literal file; run tests, builds, installs, or Git writes | Ask, even inside the project. |
| Direct access to listed credential paths | Deny both reads and writes. This includes files under `.ssh/` and `.env` samples that match the listed patterns. |

Credential denials cover the spellings listed in the policy. If a credential
store is relocated or your Mac uses a different on-disk spelling (for example,
`.ENV` instead of `.env`), add an explicit deny in both `path_read` and
`path_write`.

Use `y` to approve once (twice with the default confirmation setting). Session
approvals expire with the session. We keep a single policy by convention:
the extension still honors `config.local.json`, trusted project policy, and
per-agent overrides, but this repo doesn't use them. Auto-approve stays off
by default; opting into it bypasses prompts, not explicit denials.

**This is an approval gate, not a sandbox.** Rules check paths the extension can
identify, not every file a recursive search or subprocess opens. Computed shell
redirects may not be recognized. Git inspection can run configured helpers,
write local metadata, or fetch missing objects; use it in trusted checkouts.
Use isolation for untrusted code or when credentials must be inaccessible.
See [verification and rollout](developing.md#change-the-pi-approval-policy).

On a **fresh machine**, `chezmoi apply` writes the package declarations,
not the payloads. Pi installs missing packages when it starts or you run
`/reload`, if online. To install explicitly after applying:

```bash
pi install npm:@gotgenes/pi-permission-system
pi install npm:@tintinweb/pi-subagents
pi install npm:@dietrichgebert/ponytail
```

`pi list` shows what's registered; the permission-system review log lands in
`~/.pi/agent/extensions/pi-permission-system/logs/` (unmanaged,
ignored).

Update npm packages manually with `pi update --extensions` (run from `$HOME`
to avoid updating project packages), then restart Pi to load changed code.
This setup no longer checks for package updates or provides
`/update-pi-packages`. Repo-managed extensions still update via `chezmoi apply`,
and Pi itself via `brew upgrade pi-coding-agent`.

## Global skills

Pi auto-discovers the files installed from `dot_agents/skills/` into
`~/.agents/skills/`. No checkout, selection manifest, or Pi `skills` list is
needed. Use the commands explicitly; none are advertised to the model:

| Command | What it does |
|---|---|
| `/skill:grilling` | Stress-test a plan in rounds of questions. |
| `/skill:to-spec` | Confirm the testing approach, then open a spec issue in the current GitHub repo. It asks before publishing if the destination or `ready-for-agent` label mapping is unclear. |
| `/skill:wait-what` | Re-pitch the last message in simplified technical English. |

Edit the source files here, then `chezmoi apply` and `/reload` in open Pi
sessions. Skill files follow the [global read policy](#approval-defaults).
The imported files retain their MIT notices from
[Matt Pocock's skills](https://github.com/mattpocock/skills).

### Migrate from checkout symlinks

On the first full apply, the `run_once_before` migration unlinks entries in
`~/.agents/skills/` that point into `~/gh/skills`, including dangling links,
before chezmoi installs the three directories. It does not touch the old
checkout, unrelated entries, locks, or the retired skill cache. If a personal
skill name is already occupied by an unrelated file, directory, or symlink,
apply stops before unlinking anything. Inspect and move the conflict aside
before retrying. Both discovery parents must be real directories.

From the configured source directory (`chezmoi cd`), preview both the file
changes and the migration plan without writing to HOME:

```sh
chezmoi diff
chezmoi execute-template < run_once_before_90-migrate-skill-links.sh.tmpl |
  CHEZMOI_SOURCE_DIR="$PWD" /bin/sh -s -- --preview
```

`chezmoi diff` does not run the hook. After reviewing both previews, run a full
`chezmoi apply` with scripts enabled, then `/reload` or restart Pi. Avoid a
targeted apply during migration: it can skip the cleanup hook.

## The chezmoi-runbook skill (project-local)

`.agents/skills/chezmoi-runbook/SKILL.md` is a thin entry point to AGENTS.md
and [developing.md](developing.md), not a copy of their commands. AGENTS.md
remains the source of truth for verification and plugin changes, and applies
whether or not the skill is invoked. Edit the runbook there; no generation
or `chezmoi apply` is needed to update the local skill's instructions.

Start pi in this repo and grant project trust to use `/skill:chezmoi-runbook`.
Pi also discovers `.agents/skills/` from repo subdirectories up to the repo
root. It is unavailable in unrelated projects, and declining project trust
skips it. Run `/reload` after edits in an existing trusted repo session.

The literal `.agents/` directory stays in the source repo; chezmoi skips it
automatically and never installs it to HOME. The smoke test checks frontmatter,
links to the live runbook, the installation boundary, and (when pi is installed)
actual project discovery and trust gating.

## Retired components (upgrade cleanup)

These global components are no longer installed; the runbook is now local:

| Removed component | Installed path removed by `chezmoi apply` |
|---|---|
| Experimental chezmoi grilling and grill-me copies | `~/.pi/agent/skills/{grilling,grill-me}/` |
| Former global chezmoi-runbook skill (now project-local) | `~/.pi/agent/skills/chezmoi-runbook/` |
| Vendored code review skill (`/skill:code-review-skill`, guides, templates, analyzer) | `~/.pi/agent/skills/code-review-skill/` |
| Package-update prompt extension (`/update-pi-packages`, startup package checks) | `~/.pi/agent/extensions/package-update-prompt.ts` |
| Legacy Herdr TUI state reporter (Pi 1.5 reports status natively to core) | `~/.pi/agent/extensions/herdr-agent-state.ts` |

`.chezmoiremove` removes these exact targets on existing installs; fresh
installs receive none of these global copies. Other user skills and extensions
are left alone, as is the repo-local runbook. Restart Pi or run `/reload`
after applying to refresh discovery and unload removed extensions.
The legacy Herdr config is also retired; its runtime/state stays untouched.
See [Herdr migration](herdr.md#migrate-from-the-legacy-tui) before stopping
or uninstalling the old TUI.
The provider-usage and title-screen extensions and permission-system package
remain globally configured; the runbook is only available in this repo.

## The provider-usage extension (managed)

`dot_pi/agent/extensions/provider-usage.ts` is a global extension (pi
auto-discovers `~/.pi/agent/extensions/`) that adds one footer row below
pi's built-in stats, for whichever provider owns the active model:

```
z.ai pro · 5h 3% (resets 14:32) · week 28% (resets Sat 09:07) · 37 tok/s
gpt plus · 5h 16% (resets 14:32) · week 3% (resets Sat 09:07) · 55 tok/s
```

- **tok/s** is output tokens per second — session average (generated
tokens ÷ generation time, anchored at the first streamed token so
time-to-first-token stays out of the average — the usual convention),
accumulated from pi's message events. Appears after the first response.
- **z.ai quota** comes from `api.z.ai/api/monitor/usage/quota/limit` (the
endpoint the z.ai console itself calls), keyed by `auth.json`'s zai entry
or `ZAI_API_KEY`. Shows the 5-hour and weekly windows with reset times.
- **claude quota** comes from Anthropic's OAuth usage endpoint and only
exists when pi is `/login`-ed into Claude Pro/Max with OAuth (an API-key
auth has no plan limits and is skipped). Note pi's own docs: harness
usage draws from extra usage billed per token, not plan limits — the
claude numbers reflect overall plan headroom (Claude Code, claude.ai),
not what pi consumes.
- **gpt quota** comes from `chatgpt.com/backend-api/wham/usage` (what the
Codex CLI reads) and only exists when pi is `/login`-ed into ChatGPT
Plus/Pro — pi's ChatGPT-plan provider id is `openai-codex`. The plain
API-key `openai` provider is metered billing, has no plan limits, and
stays hidden.

Quota polls every 60s (active provider only) and on model switches;
failed polls keep the last known-good quota, which ages out after ten
minutes. Fetches are aborted on session teardown and failures never
block pi. Colors reuse pi's theme (dim
labels; warning >70%, error >90% — the same thresholds as the context %).

## The title-screen extension (managed)

`dot_pi/agent/extensions/title-screen.ts` replaces pi's built-in startup
header with a splash. session_start fires on every launch AND on
`/new`, `/resume`, `/fork` and `/reload` — pi resets extension-managed
UI (the header with it) before each rebind — so the splash re-installs
on every reason; skipping any would strand the stock header for the
rest of the process. Terminals narrower than the glyph get a compact
one-liner instead of a wrapped block:

```
  ████████████
  ████████████
  ████    ████
  ████    ████
  ████████    ████
  ████████    ████
  ████        ████
  ████        ████
  gpt-6.1-terra · medium
```

- The glyph is the pi logo mark itself (pi.dev's logo: a squared "P"
  with a square counter plus the "i" block, on its 4×4 grid, each cell
  rendered 4 chars × 2 rows so the mark comes out square), and
  everything sits at a two-space indent — enough air that the block
  glyphs don't sit on the terminal border (the render is still
  width-independent).
- ONE color for the whole block: the `text` role — the plain output-text
  color, so the mark reads as the content it captions, not chrome. The
  dotfiles themes map the role to the terminal's default foreground —
  exactly the color pi renders assistant output in, on a light or dark
  background alike. Roles only, the
  same indexed slots the generated themes carry — the splash follows the
  active dotfiles-{light,dark} theme and, through it, the viewing
  terminal's palette, even over SSH. Styling happens at render time
  against pi's live theme object, so an OS appearance flip re-tints it
  mid-session.
- The caption is snapshotted at install time — the model id and, for
  reasoning models only, the thinking level then in effect (pi's footer
  keeps tracking the live values; it spells a reasoning model's off as
  `thinking off`, the caption as plain `off`). With no model — no
  resolvable auth or catalogue — the caption drops out entirely. The
  splash is not expandable, so ctrl+o has nothing to reveal;
  `/builtin-header` brings the keybinding hints back and
  `/title-screen` re-installs the splash.
- Guarded by `scripts/test-title-screen.mjs` (jiti-loaded like pi loads
  it) and the smoke test's orphan-hex scan — the extension must never
  carry a hardcoded hex.

## Keys and commands worth remembering

`dot_pi/agent/keybindings.json` pins Pi's standard word navigation/deletion
bindings. In particular, Ctrl+W deletes the previous word, not word-right:
Herdr sends Ctrl+W for Option+Backspace. The matching four client shortcuts
are reconciled on apply; see [Herdr word-editing shortcuts](herdr.md#word-editing-shortcuts).
The complete Pi keybindings file is managed; keep additional customizations
in its source rather than editing the installed copy. After applying on a
Mac, run `/reload` in its open Pi conversations. Applying on one Mac does
not deploy files to another; synchronize the repo and apply there too.

Inside a conversation:

| Key / command | Action |
|---|---|
| `Shift+Enter` | Newline without submitting (inside tmux, requires extended keys) |
| `Alt-⌦` (alt+delete) | Kill next word — matched in zsh for parity |
| `/model` | Change model; **Ctrl+S** in that picker saves it as the default (that's what drifts settings.json) |
| `/login` | Choose ChatGPT/Codex for the default provider, or Z.ai as an alternative; Z.ai credentials in `auth.json` take precedence over `ZAI_API_KEY` |
| `/export` | Read-only HTML dump of the conversation |

From the shell:

| Command | Action |
|---|---|
| `pi` | New conversation in the current terminal |
| `pi -n "topic"` | New conversation with an explicit session/topic name |
| `pi -c` | Resume the most recent conversation in this project |
| `pi -r` | Resume: pick a conversation from a list |
| `pi -p "..."` | One-shot print mode |

## Sessions and privacy

Conversations auto-save under `~/.pi/agent/sessions/` — unmanaged
(transcripts), listed in `.chezmoiignore` so an accidental `chezmoi add
~/.pi` can't sweep them into the repo. Same for `auth.json` (a copy of
the API key — a secret) and `models-store.json` (a catalog cache pi
refetches itself).
