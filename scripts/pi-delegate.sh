#!/usr/bin/env bash
set -euo pipefail

DEFAULT_MODEL="${PI_DELEGATE_MODEL:-openai-codex/gpt-5.4}"
DEFAULT_THINKING="${PI_DELEGATE_THINKING:-xhigh}"

# Extensions whose lazily-created handles keep pi's Node event loop alive in
# print (-p) mode, so the run finishes the work but never exits / never returns
# an exit code. pi-mcp-adapter is the known offender: when the agent reaches for
# an MCP tool it spawns stdio child processes (npx playwright/context7/...) and
# starts a local SSE/HTTP UI server; those handles aren't fully torn down at
# shutdown, so libuv never drains. Short tasks that never touch MCP exit fine,
# which is why this only bit longer background tasks.
#
# Rather than disable ALL extensions (-ne / --no-extensions), we keep every
# installed extension EXCEPT the offenders: load discovery off (-ne) then re-add
# each kept extension via -e. Override the skip-list with PI_DELEGATE_EXCLUDE
# (comma/space separated package-name fragments); empty = exclude nothing.
DEFAULT_EXCLUDE="${PI_DELEGATE_EXCLUDE:-pi-mcp-adapter}"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--json] [--read-only] [--with-mcp|--lean] [--dry-run] [pi args...] [--] [prompt...]

Defaults:
  pi -p --model ${DEFAULT_MODEL} --thinking ${DEFAULT_THINKING} --no-session
  Extensions: load all installed EXCEPT (${DEFAULT_EXCLUDE}) so the run exits cleanly.

Extension policy:
  (default)        load every installed extension except the leak-prone ones
                   (-ne + -e <each kept> + --approve). Guarantees a clean exit.
  --with-mcp       normal extension discovery, INCLUDING the MCP adapter.
                   Full MCP/UI capability, but the process may not return an
                   exit code on its own after MCP is used (the original bug).
  --lean           disable ALL extensions (plain -ne). Fastest, no MCP/web/etc.

Notes:
  - --approve is added automatically with the default policy so the explicitly
    loaded (-e) extensions don't block on a trust prompt. Pass --no-approve to
    opt out (extensions may then fail to load non-interactively).
  - pass --json for pi --mode json
  - pass --read-only to restrict tools to read, grep, find, ls
  - if you pass your own -e/--extension or -ne/--no-extensions, that takes over
    and the automatic policy is skipped.
  - override the skip-list with PI_DELEGATE_EXCLUDE="pi-mcp-adapter,pi-foo".
EOF
}

mode=(-p)
want_read_only=0
dry_run=0
ext_policy="selective"   # selective | all | none | manual
pass_args=()

while (($#)); do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --dry-run)
      dry_run=1
      ;;
    --json)
      mode=(--mode json)
      ;;
    --read-only)
      want_read_only=1
      ;;
    --with-mcp|--all-extensions)
      ext_policy="all"
      ;;
    --lean)
      ext_policy="none"
      ;;
    --no-extensions|-ne)
      # honor an explicit lean request; do not also auto-manage extensions
      ext_policy="none"
      ;;
    *)
      pass_args+=("$1")
      ;;
  esac
  shift
done

has_session_flag=0
has_model_override=0
has_thinking_flag=0
has_tool_flag=0
has_approve_flag=0

if [[ ${#pass_args[@]} -gt 0 ]]; then
  for arg in "${pass_args[@]}"; do
    case "$arg" in
      -c|--continue|-r|--resume|--session|--session-id|--session-dir|--fork|--no-session)
        has_session_flag=1
        ;;
    esac

    case "$arg" in
      --model|--provider)
        has_model_override=1
        ;;
    esac

    case "$arg" in
      --thinking)
        has_thinking_flag=1
        ;;
    esac

    case "$arg" in
      --tools|-t|--exclude-tools|-xt|--no-tools|-nt|--no-builtin-tools|-nbt)
        has_tool_flag=1
        ;;
    esac

    case "$arg" in
      --approve|-a|--no-approve|-na)
        has_approve_flag=1
        ;;
    esac

    # If the caller controls extensions explicitly, step aside.
    case "$arg" in
      -e|--extension)
        ext_policy="manual"
        ;;
    esac
  done
fi

# --- Build extension flags -------------------------------------------------
# selective -> -ne plus -e for every installed extension except the skip-list
# none      -> -ne (no extensions at all)
# all       -> nothing (normal discovery; may not return cleanly)
# manual    -> nothing (caller passed their own -e / extension flags)
ext_args=()
case "$ext_policy" in
  selective)
    exclude_regex="$(printf '%s' "$DEFAULT_EXCLUDE" | tr ', ' '\n\n' | grep -v '^$' | paste -sd'|' - || true)"
    kept_paths=()
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      kept_paths+=("$p")
    done < <(
      pi list 2>/dev/null \
        | awk '/^[[:space:]]*\//{print $1}' \
        | { if [ -n "$exclude_regex" ]; then grep -viE "$exclude_regex" || true; else cat; fi; }
    )

    # Always disable discovery so the offenders never auto-load...
    ext_args+=(-ne)
    # ...then re-add each kept extension explicitly.
    if [[ ${#kept_paths[@]} -gt 0 ]]; then
      for p in "${kept_paths[@]}"; do
        [ -n "$p" ] && ext_args+=(-e "$p")
      done
    fi
    # Explicit -e loads prompt for trust; auto-approve unless caller decided.
    if [[ ${#kept_paths[@]} -gt 0 && $has_approve_flag -eq 0 ]]; then
      ext_args+=(--approve)
    fi
    ;;
  none)
    ext_args+=(-ne)
    ;;
  all|manual)
    : # leave extension handling to pi / the caller
    ;;
esac

cmd=(pi "${mode[@]}")

if [[ $has_model_override -eq 0 ]]; then
  cmd+=(--model "$DEFAULT_MODEL")
fi

if [[ $has_model_override -eq 0 && $has_thinking_flag -eq 0 ]]; then
  cmd+=(--thinking "$DEFAULT_THINKING")
fi

if [[ $has_session_flag -eq 0 ]]; then
  cmd+=(--no-session)
fi

if [[ $want_read_only -eq 1 && $has_tool_flag -eq 0 ]]; then
  cmd+=(--tools read,grep,find,ls)
fi

if [[ ${#ext_args[@]} -gt 0 ]]; then
  cmd+=("${ext_args[@]}")
fi

if [[ ${#pass_args[@]} -gt 0 ]]; then
  cmd+=("${pass_args[@]}")
fi

if [[ $dry_run -eq 1 ]]; then
  printf '%q ' "${cmd[@]}"
  printf '\n'
  exit 0
fi

exec "${cmd[@]}"
