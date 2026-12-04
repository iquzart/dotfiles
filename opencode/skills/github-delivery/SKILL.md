---
name: github-delivery
description: GitHub repositories, pull requests, GitHub Actions delivery pipelines, release promotion, and deployment governance. Use for software delivery workflows.
---
# GitHub Delivery

## Scope boundary

Use this skill for environments, branch protection, release orchestration, and deployment governance. Use `github-development` to author GitHub Actions workflow YAML and action configuration.

Preserve branch and environment protection, least-privilege permissions, provenance, promotion gates, and rollback paths. Use `github-development` for strict workflow generation. Production delivery requires approval.

## Commit messages

### Subject

Inspect the current branch before committing. A ticket is a standalone, uppercase `SRE-<digits>` token anywhere in the branch name. On each side of the token, require either the edge of the branch name or a non-alphanumeric separator such as `/`, `_`, or `-`.

Start the subject with `[SRE-<digits>] ` when exactly one distinct ticket is present. If more than one distinct ticket is present, ask which to use before committing. If no ticket matches, add no ticket. Do not infer a ticket from the task or other context.

Use a concise conventional subject, `type(scope): summary` (scope is optional), using the repository's normal types and scopes. If applicable, put the ticket prefix before the conventional subject. Do not add `[AI-generated]`, `[agent:<agent-name>]`, or `[opencode]` anywhere in the message.

### Body

After a blank line, write a body that states what actually changed, based on the staged diff rather than the task description or unstaged work. Explain the problem, why the change was made, or the relevant tradeoff when supported by evidence. Do not invent rationale. Keep simple changes brief.

### Trailers

After another blank line, add either or both of these Git trailers when verified, in this order:

- `Assisted-By: <agent-name>` for the agent that materially assisted with the change or message.
- `Model: <model-id>` for the model actually used for that assistance. Do not assume the configured or selected model was used.

Omit any unverified trailer; omit the whole block if neither applies. Do not use placeholder values, copy metadata from examples, or add a `Reviewed-By` trailer to generated messages.

### Examples

Illustrative SRE branch: `feature/SRE-4367-billing`. The example assumes both shown metadata values are verified.

```text
[SRE-4367] fix(billing): deduplicate webhook retries

Webhook retries could enqueue the same billing operation more than once.
Use the provider event ID as the idempotency key so repeated deliveries
reuse the first result. This adds a lookup but avoids duplicate charges.

Assisted-By: backend-engineer
Model: claude-sonnet-4-6
```

Illustrative non-SRE branch: `fix/readme-typo`. The model is unverified and omitted.

```text
docs: correct the local setup command

The README named a setup target that does not exist. Use the existing
make target so new contributors can follow the documented setup steps.

Assisted-By: technical-writer
```
