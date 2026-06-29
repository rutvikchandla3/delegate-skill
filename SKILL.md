---
name: delegate-skill
description: Delegate one phase of a task to another CLI agent via print mode (-p). Plan with one model, execute with another, validate with a third. Use when you want to offload execution to pi+Codex, or get a plan/diff reviewed by Claude with no stake in the answer.
auto_invoke: true
triggers:
  - delegate to pi
  - delegate to claude
  - execute with pi
  - validate with claude
  - review this diff with another model
  - plan execute validate
---

# Delegate Skill

Route each phase of a task to whichever CLI agent is best at it. Plan with the
model that reasons best, execute with the one that writes the cleanest code,
validate with a third that has no stake in either answer.

```
        ┌──────────────┐
        │   Claude     │  plan + creative review + final validation
        └──────┬───────┘
               │  pi-delegate.sh "...execute this..."
               ▼
        ┌──────────────┐
        │  pi + Codex  │  execution (write / run the code)
        └──────┬───────┘
               │  claude-delegate.sh "...review this diff..."
               ▼
        ┌──────────────┐
        │   Claude     │  validate (no stake in what it checks)
        └──────────────┘
```

Each call is one-shot print mode (`-p`): one prompt in, final answer out, clean
exit, no shared memory. You pipe the result back into the calling agent.

## Wrappers

- `scripts/pi-delegate.sh` — **Claude → pi (+ Codex)**. Execution, repo-aware
  coding, running tests. Defaults: `pi -p --model openai-codex/gpt-5.4
  --thinking xhigh --no-session`, with extensions loaded selectively so the run
  exits cleanly.
- `scripts/claude-delegate.sh` — **pi / anywhere → Claude**. Planning, diff
  review, validating creative work. Wraps `claude -p`; reads stdin as extra
  context.

## When to use which

| You're in | You need | Call |
|---|---|---|
| Claude | something executed / run | `pi-delegate.sh` |
| Claude | a read-only audit | `pi-delegate.sh --read-only` |
| pi | a plan reviewed | `claude-delegate.sh` |
| pi | a diff validated | `git diff \| claude-delegate.sh "..."` |

## pi-delegate.sh flags

- (default) load all installed extensions except leak-prone ones, clean exit
- `--read-only` restrict to read,grep,find,ls
- `--json` structured event stream (`pi --mode json`)
- `--with-mcp` keep the MCP adapter (may not exit on its own; wrap in `timeout`)
- `--lean` disable all extensions (fastest startup)
- `--dry-run` print the command instead of running it
- env: `PI_DELEGATE_MODEL`, `PI_DELEGATE_THINKING`, `PI_DELEGATE_EXCLUDE`

## claude-delegate.sh flags

- `--read-only` restrict Claude to Read/Grep/Glob (review/validate only)
- `--json` stream structured JSON events
- `--unsafe` add `--dangerously-skip-permissions` (trusted repos only)
- `--model <name>` override the model
- `--dry-run` print the command instead of running it
- stdin, if piped, is appended to the prompt as context
- env: `CLAUDE_DELEGATE_MODEL`

## Examples

```bash
# Claude → pi+Codex: implement a plan and run tests
pi-delegate.sh @plan.md "Implement this plan. Run the tests when done."

# Claude → pi: read-only audit
pi-delegate.sh --read-only "Audit src/ for accessibility issues."

# pi → Claude: validate a diff with a model that didn't write it
git diff | claude-delegate.sh "Review this diff for correctness and edge cases."

# pi → Claude: stress-test a plan, no approval prompts
claude-delegate.sh --unsafe "Poke holes in this migration plan: <plan>"
```

## Rules

- Run from the repo root you want the delegate to inspect.
- Keep prompts outcome-focused: goal, constraints, validation, expected output.
- Prefer `@file` or stdin for large context instead of pasting inline.
- `--unsafe` / `--approve` trust repo-local agent config; only delegate into
  repos you trust.
- Use print mode unless the caller needs structured events; then use `--json`.
