#!/usr/bin/env bash
# claude-delegate.sh — call Claude headless from another agent (e.g. from pi).
#
# The reverse of pi-delegate.sh. Use this when the agent you're in needs a
# plan reviewed, a diff validated, or creative work checked by a model that
# has no stake in the answer it's looking at.
#
# Runs `claude -p` (print / headless mode): one prompt in, final answer out,
# no chat UI, clean exit — so you can pipe it or capture its stdout.
#
# Usage:
#   claude-delegate.sh "Poke holes in this plan: <plan text>"
#   git diff | claude-delegate.sh "Review this diff for correctness."
#   claude-delegate.sh --read-only @design.md "Validate this design."
#   echo "<text>" | claude-delegate.sh --json "Score this draft 1-10 with reasons."
#
# Flags:
#   --read-only     restrict Claude to read-only tools (review/validate only)
#   --json          stream structured JSON events instead of plain text
#   --unsafe        add --dangerously-skip-permissions (no approval prompts).
#                   Only for trusted repos in non-interactive runs.
#   --model <name>  override the model (default: inherit Claude's default)
#   --dry-run       print the command instead of running it
#   anything else   passed straight through to `claude`
#
# stdin, if present, is appended to the prompt as context.

set -euo pipefail

DEFAULT_MODEL="${CLAUDE_DELEGATE_MODEL:-}"   # empty = let Claude pick its default

mode=(-p)
read_only=0
unsafe=0
dry_run=0
model="$DEFAULT_MODEL"
pass_args=()
prompt_parts=()

while (($#)); do
  case "$1" in
    -h|--help)
      sed -n '2,30p' "$0"; exit 0 ;;
    --read-only)
      read_only=1 ;;
    --json)
      mode=(-p --output-format stream-json --verbose) ;;
    --unsafe|--dangerous|--yolo)
      unsafe=1 ;;
    --model)
      shift; model="${1:-}" ;;
    --dry-run)
      dry_run=1 ;;
    --)
      shift
      while (($#)); do prompt_parts+=("$1"); shift; done
      break ;;
    -*)
      pass_args+=("$1") ;;        # unknown flag -> pass through to claude
    *)
      prompt_parts+=("$1") ;;
  esac
  shift
done

# Assemble the prompt: positional args, then stdin (if piped) as extra context.
prompt="${prompt_parts[*]:-}"
if [ ! -t 0 ]; then
  stdin_data="$(cat)"
  if [ -n "$stdin_data" ]; then
    if [ -n "$prompt" ]; then
      prompt="$prompt"$'\n\n--- context (stdin) ---\n'"$stdin_data"
    else
      prompt="$stdin_data"
    fi
  fi
fi

if [ -z "$prompt" ]; then
  echo "claude-delegate: no prompt given (pass text and/or pipe stdin)" >&2
  exit 2
fi

cmd=(claude "${mode[@]}")
[ -n "$model" ] && cmd+=(--model "$model")
[ "$read_only" -eq 1 ] && cmd+=(--allowedTools "Read,Grep,Glob")
[ "$unsafe" -eq 1 ] && cmd+=(--dangerously-skip-permissions)
[ "${#pass_args[@]}" -gt 0 ] && cmd+=("${pass_args[@]}")
cmd+=("$prompt")

if [ "$dry_run" -eq 1 ]; then
  printf '%q ' "${cmd[@]}"; printf '\n'; exit 0
fi

exec "${cmd[@]}"
