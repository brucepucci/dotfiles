# pi — the coding agent

[`pi`](https://github.com/earendil-works/pi) is the terminal coding agent
this whole setup orbits: an agent you converse with in the terminal, which
reads files, runs commands, and edits code. Its default model and scoped model
cycle are configured in `dot_pi/agent/settings.json.tmpl` (see
[Model cycle](#model-cycle)). Run Pi in one split, with [ttt](ttt.md) or
[Git/lazygit](git.md) in another for editing or review.

The pieces, kept deliberately separate:

| Piece | Where it lives | Managed? |
|---|---|---|
| The binary | Homebrew: `pi-coding-agent` (in the Brewfile; the formula wraps the npm package in its own keg and pulls `node`) | installed, not configured, by this repo |
| Settings + themes | `dot_pi/agent/` → `~/.pi/agent/settings.json`, `~/.pi/agent/themes/dotfiles-{light,dark}.json` | **yes — chezmoi templates** |
| Word-editing bindings | `dot_pi/agent/keybindings.json` → `~/.pi/agent/keybindings.json` | **yes — plain static file** |
| Personal skills | `dot_agents/skills/` → `~/.agents/skills/` | **yes — plain files, explicit commands only** |
| The chezmoi-runbook skill | `.agents/skills/chezmoi-runbook/SKILL.md` (`/skill:chezmoi-runbook`) | **repo-local only — never installed to HOME** |
| The title-screen extension | `dot_pi/agent/extensions/title-screen.ts` → `~/.pi/agent/extensions/title-screen.ts` | **yes — plain static file** |
| Subagents and Ponytail packages | `"packages"` in `dot_pi/agent/settings.json.tmpl` | **yes — entries only; npm payloads unmanaged** |
| Provider credentials | OpenRouter via `/login openrouter` → `~/.pi/agent/auth.json` | **no — credentials are secrets, never in the repo** |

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

Model defaults and scope live in `dot_pi/agent/settings.json.tmpl`; edit that
source file, not the generated `~/.pi/agent/settings.json`. The model fields
below are a format template: replace each angle-bracket placeholder with a
real value.

```json
{
  "defaultProvider": "<provider-id>",
  "defaultModel": "<model-id>",
  "defaultThinkingLevel": "<thinking-level>",
  "enabledModels": [
    "<provider-id>/<model-pattern>:<thinking-level>"
  ],
  "theme": "dotfiles-light/dotfiles-dark",
  "packages": [
    "npm:@tintinweb/pi-subagents",
    "npm:@dietrichgebert/ponytail"
  ]
}
```

- `defaultProvider` is the provider ID. `defaultModel` is the model ID exactly
  as the provider reports it, without an added provider prefix or thinking
  suffix. `defaultThinkingLevel` accepts `off`, `minimal`, `low`, `medium`,
  `high`, `xhigh`, or `max`; choose a level the model supports.
- `enabledModels` is an ordered array of
  `<provider-id>/<model-pattern>:<thinking-level>` strings. The array order is
  the `Ctrl+P` cycle order, and the suffix sets the thinking level for that
  scoped entry. This repo includes the suffix explicitly; without it,
  `defaultThinkingLevel` is the fallback.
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

### Model cycle

Run `/login openrouter` in Pi. Choose **Sign in with OpenRouter** to finish
in your browser, or choose the API-key option for a key you already have.
Then start a fresh Pi process. Set privacy preferences and spending limits in
OpenRouter; account restrictions can affect which models your key can use.

On a fresh session, Pi prefers the first available `enabledModels` entry over
the saved `defaultProvider`/`defaultModel`. To change the default while using
a scope, update the default fields and put that model first in
`enabledModels`. `Ctrl+P` cycles through the available entries in array order.
A scoped entry's thinking suffix takes precedence over `defaultThinkingLevel`.
The suffixes do not apply to manual `/model` selection.

To prevent fuzzy matching from selecting a similarly named variant, this repo
writes each exact model ID as a glob by removing its final character and
appending that character in square brackets. Bracket only the final character,
immediately before the thinking suffix:

```text
<provider-id>/<model-id-without-final-character>[<final-character>]:<thinking-level>
```

An unavailable exact match is skipped rather than replaced by a similarly
named variant. If no entries match (for example, before provider sign-in), Pi
falls back to its normal startup selection, including the saved default, and
cycles all available models. The scope is not an access restriction: other
credentials stay untouched, and resumed sessions may retain their previous
model and thinking level.

## Packages (npm extensions)

`packages` in `settings.json` carries npm-installed extensions:

- **`@tintinweb/pi-subagents`** — Claude Code-style child Pi sessions via
  the `Agent` tool, with foreground/background runs and built-in
  general-purpose, Explore, and Plan agents. Uses the package's defaults;
  no custom agent configuration is managed here. Unpinned; update with `pi update --extensions`. After restarting
  Pi, `/agents` opens agent management and settings.

- **[`@dietrichgebert/ponytail`](https://github.com/DietrichGebert/ponytail)** —
  coding guidance and review/audit commands. Active by default in `full`
  mode; use `/ponytail status` to check it or `/ponytail off` to disable it
  for the current session. Unpinned, like the other npm packages.

On a **fresh machine**, `chezmoi apply` writes the package declarations,
not the payloads. Pi installs missing packages when it starts or you run
`/reload`, if online. To install explicitly after applying:

```bash
pi install npm:@tintinweb/pi-subagents
pi install npm:@dietrichgebert/ponytail
```

`pi list` shows what's registered.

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
sessions. The imported files retain their MIT notices from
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
| Provider-usage extension (plan quota and output tokens per second) | `~/.pi/agent/extensions/provider-usage.ts` |
| Former permission-system policy | `~/.pi/agent/extensions/pi-permission-system/config.json` |
| Legacy Herdr TUI state reporter (Pi 1.5 reports status natively to core) | `~/.pi/agent/extensions/herdr-agent-state.ts` |

`.chezmoiremove` removes these exact targets on existing installs; fresh
installs receive none of these global copies. Other user skills and extensions
are left alone, as is the repo-local runbook. Restart Pi or run `/reload`
after applying to refresh discovery and unload removed extensions.
The legacy Herdr config is also retired; its runtime/state stays untouched.
See [Herdr migration](herdr.md#migrate-from-the-legacy-tui) before stopping
or uninstalling the old TUI.
The old permission-system logs and npm payload are left untouched. Removing the
package also removes its approval prompts and credential-path denials; use
isolation when credentials must be inaccessible.
Pi's built-in footer and the title-screen extension remain.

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
  <model-id> · <thinking-level>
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
| `/model` | **Enter** selects a model for this session. **Ctrl+S** saves it as the startup default and can add it to the cycle, changing the installed settings until the next apply. |
| `/login openrouter` | Sign in to the provider used by the managed model cycle |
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
