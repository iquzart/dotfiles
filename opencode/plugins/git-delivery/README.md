# Git delivery slash commands

- `/gc` generates a conventional subject and a body from the staged patch.
- `/gcc` or `/git-commit-compact` generates a conventional subject only, with
  no body or trailers.
- `/git-commit` keeps the existing editor. Only the two AI paths described
  above send a staged patch.

The AI paths use the active OpenCode chat model and variant. To use a different
model **for this commit only**, put `--pick-model` first: `/gc --pick-model`,
`/gcc --pick-model`, or `/git-commit-compact --pick-model`. Choose from the
enabled text chat models listed by OpenCode. The override uses that model's
default variant and does not change the chat selection. The selected model
must be resolvable by OpenCode's stateless endpoint; a workspace-only model
may not be available there.

With no staging arguments, only the current index is used. Existing staging
options still apply: for example `/gc --pick-model -- "docs/setup guide.md"`
stages just the named path (when the index is empty), and `/gcc -a` explicitly
stages all changes first. The submitted patch is always from the resulting
index snapshot, never directly from working-tree files. If you cancel or
generation fails, any changes staged at your request remain staged.

The preview shows the full proposed message and the provider, model, and
variant OpenCode used to resolve the request. Press Enter to commit or Escape
to cancel. Review the factual claims before confirming. The plugin does not
retry with another model or switch to an editor on AI failure. It adds only
the applicable branch-derived SRE prefix, asking which ticket to use when
there are multiple matches. OpenCode's stateless text endpoint returns text,
not a provider attestation of downstream routing, so the AI commands do not
add a `Model` trailer. Normal Git hooks still run and can reject or change
the commit message.

## Data and limits

These commands send the checked staged patch, including the configured nearby
context, through OpenCode's existing stateless text endpoint. They do not send
chat history, recent commit subjects, branch names, working-tree contents, or
tools. No separate provider setup or plugin API key is used. Git must support
`--attr-source` so the patch uses staged attributes; external diff drivers and
textconv are disabled. Renames are presented as deletion and addition. The
commands refuse unsupported file modes, changes with no text hunks (such as
mode-only or empty-file changes), binary or non-UTF-8 patches, common
sensitive file paths, recognizable credential patterns, and patches exceeding
the budget. They do not send partially truncated patches.

Secret detection is heuristic, not a guarantee. Staged changes and nearby
context can contain sensitive data that patterns do not catch. Use the editor
path if policy does not allow the patch to go to a model.

The default entry `"./plugins/git-delivery"` in `cli.json` needs no options.
To tune the limits, replace that entry with a package declaration like:

```json
{
  "package": "./plugins/git-delivery",
  "options": {
    "contextLines": 3,
    "maxPatchBytes": 32768,
    "maxResponseBytes": 4096
  }
}
```

All three values are optional integers. Allowed ranges are `0–10` context
lines, `1024–131072` UTF-8 patch bytes, and `256–16384` UTF-8 response bytes.
The AI paths reject unknown options, including a configured model or key.
The model is asked to stay within the response budget; oversized responses
are rejected locally. OpenCode 2.4.4's stateless text API does not expose a
provider output-token cap, so this limit does not cap provider generation or
billing. The instructions and JSON encoding add prompt overhead, so the
patch budget does not guarantee that a particular model has enough context.
