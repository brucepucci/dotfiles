---
name: to-spec
description: "Turn the current conversation into a spec and publish it as an issue in the current GitHub repository."
disable-model-invocation: true
---

Synthesize the current conversation and codebase understanding into a spec; do not reopen the design interview.

Use GitHub Issues in the repository you're working on. Identify it from its Git remotes and verify the destination with `gh repo view <owner/repo> --json nameWithOwner`. If there's no clear GitHub destination (for example, both a fork and upstream are plausible), ask the user which repository to use.

Read the project's instructions for the label mapped to `ready-for-agent`. If the mapping is missing or ambiguous, ask before publishing.

## Process

1. Explore the repo to understand the current state of the codebase, if you haven't already. Use the project's domain glossary vocabulary throughout the spec, and respect any ADRs in the area you're touching.

2. Sketch out the seams at which you're going to test the feature. Existing seams should be preferred to new ones. Use the highest seam possible. If new seams are needed, propose them at the highest point you can. The fewer seams across the codebase, the better - the ideal number is one.

Wait for the user to confirm that these seams match their expectations.

3. Write the spec using the template below, then publish it with `gh issue create --repo <owner/repo>` targeting the verified repository. Apply the mapped `ready-for-agent` label and report the issue URL; no additional triage is needed.

<spec-template>

## Problem Statement

The problem that the user is facing, from the user's perspective.

## Solution

The solution to the problem, from the user's perspective.

## User Stories

A LONG, numbered list of user stories. Each user story should be in the format of:

1. As an <actor>, I want a <feature>, so that <benefit>

<user-story-example>
1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
</user-story-example>

This list of user stories should be extremely extensive and cover all aspects of the feature.

## Implementation Decisions

A list of implementation decisions that were made. This can include:

- The modules that will be built/modified
- The interfaces of those modules that will be modified
- Technical clarifications from the developer
- Architectural decisions
- Schema changes
- API contracts
- Specific interactions

Do NOT include specific file paths or code snippets. They may end up being outdated very quickly.

Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it within the relevant decision and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.

## Testing Decisions

A list of testing decisions that were made. Include:

- A description of what makes a good test (only test external behavior, not implementation details)
- Which modules will be tested
- Prior art for the tests (i.e. similar types of tests in the codebase)

## Out of Scope

A description of the things that are out of scope for this spec.

## Further Notes

Any further notes about the feature.

</spec-template>
