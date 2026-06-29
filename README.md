# delegate-skill

Plan with one model. Execute with another. Validate with a third.

A Claude / pi skill for delegating a single phase of a task to another CLI agent
over print mode (`-p`). One agent calls another headless, gets the answer back,
and keeps going. The duct-tape version of [Sakana Fugu](https://sakana.ai/fugu/).

## What it is

Two thin wrappers over `-p` (print / headless mode: one prompt in, final answer
out, clean exit):

| script | direction | use it for |
|---|---|---|
| `pi-delegate.sh` | Claude → pi (+ Codex) | execution, repo-aware coding, running things |
| `claude-delegate.sh` | pi / anywhere → Claude | planning, reviewing a diff, validating creative work |

No shared memory between agents. Just prompts across the boundary. The point:
a second model with no stake in the first one's answer is the cheapest reviewer
you'll ever have.

## Install

```bash
git clone https://github.com/rutvikchandla3/delegate-skill.git ~/.claude/skills/delegate-skill
chmod +x ~/.claude/skills/delegate-skill/scripts/*.sh
```

Claude Code auto-discovers skills in `~/.claude/skills/`. For pi, clone anywhere
and put `scripts/` on your `PATH` (or into pi's skills dir).

## How to prompt the agent

Once installed, ask in plain language and the agent picks up the skill:

- "Delegate this implementation to pi and run the tests."
- "Use claude-delegate to review this diff before I commit."
- "Plan it here, execute with pi, then validate with claude."

## Examples (call directly)

```bash
S=~/.claude/skills/delegate-skill/scripts

# Claude → pi+Codex: execute a plan, run tests
$S/pi-delegate.sh @plan.md "Implement this. Run the tests when done."

# read-only audit, no writes
$S/pi-delegate.sh --read-only "Audit src/ for accessibility issues."

# pi → claude: validate a diff with a model that didn't write it
git diff | $S/claude-delegate.sh "Review this diff for correctness and edge cases."

# get a plan poked at, no permission prompts
$S/claude-delegate.sh --unsafe "Poke holes in this migration plan: <plan>"
```

## How it works

`-p` runs an agent on a single prompt with no chat UI and exits cleanly, so you
can pipe it. Plan with the model that reasons best, execute with the one that
writes the cleanest code, validate with a third that has no stake in either
answer. Splitting a task by what each model is good at stopped feeling like a
hack and started feeling like the obvious way to work.

See `SKILL.md` for the full flow, flags, and rules.

## License

MIT
