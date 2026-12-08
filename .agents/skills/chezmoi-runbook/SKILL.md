---
name: chezmoi-runbook
description: Verify dotfiles changes after any edit and before pushing or opening a PR. Use the scratch-home smoke test, preview live target changes, and follow task-specific checks.
---

# Dotfiles verification

This skill is local to this repository, not a general chezmoi runbook.
Resolve the links below relative to this skill directory; the repository root
is `../../..`. Work from that root before running verification commands.

1. Read [AGENTS.md](../../../AGENTS.md) completely. Its rules apply whether
   or not this skill is invoked.
2. Follow [Verifying a change](../../../AGENTS.md#verifying-a-change) after
   every change and again before pushing or opening a PR.
3. Read [the maintainer's guide](../../../docs/developing.md) for the test
   pyramid, task-specific checks, settings drift, and rollback.

AGENTS.md is the source of truth for commands and verification requirements.
Do not copy them into this skill; keep this file a thin entry point to the
repo's live documentation. Report which checks passed, any skips or failures,
and any unrelated target drift left untouched.
