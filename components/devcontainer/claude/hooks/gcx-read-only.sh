#!/bin/bash
## Claude Code PreToolUse hook (matcher: Bash) that keeps gcx (Grafana Cloud CLI) read-only.
##
## The permission deny list in ~/.claude/settings.json only blocks the gcx write commands it knows by
## name. This hook is the second layer: it inspects every gcx invocation in a Bash command line and
## blocks it when its command path contains a verb that changes state in Grafana Cloud (create, delete,
## push, prompt, ...), when it uses --force, or when GCX_AUTO_APPROVE is set. New gcx write commands
## that follow these verb conventions are blocked without updating the deny list.
##
## This is a guardrail for Claude's own actions, not a security boundary. Real read-only access is
## enforced by the Grafana token (service account with read-only roles).
##
## Input:  hook JSON on stdin (tool_input.command holds the Bash command line).
## Output: exit 0 to let the command continue through the normal permission checks,
##         exit 2 with a reason on stderr to block it. Any internal error also blocks (fail closed).

set -o nounset
set -o pipefail
set -o errtrace

trap 'echo "gcx-read-only hook failed; blocking the command to stay on the safe side." >&2; exit 2' ERR

## Command path tokens that mean a state change in Grafana Cloud (exact match).
readonly WRITE_VERBS=" acknowledge add annotate api apply archive cancel close configure create deactivate delete deploy dismiss edit emit escalate exclude generate import include install judge link login mode new pause prompt prune publish push remove reset resolve restore resume rotate run save scaffold serve set setup share signup silence snapshot start stop test test-run unacknowledge unarchive uninstall unlink unresolve unset unsilence update upsert use use-context "

## Command path tokens with these prefixes are state changes as well (create-token, delete-alert, ...).
readonly WRITE_PREFIXES="create- update- delete- apply- start- stop- add- remove- reset- set-"

## Wrappers that may precede the actual command.
readonly WRAPPERS=" builtin command env exec nice nohup stdbuf sudo time timeout watch xargs "

block() {
  echo "Blocked by gcx-read-only hook: $1. Grafana Cloud access from this devcontainer is read-only. Only query and read existing data (list, get, query, labels, ...). Never create, change or delete anything, never create investigations and never send prompts to Grafana Assistant." >&2
  exit 2
}

strip_quotes() {
  local token="$1"
  token="${token#[\"\']}"
  token="${token%[\"\']}"
  echo "$token"
}

is_write_token() {
  local token="$1"
  local prefix
  [[ "$WRITE_VERBS" == *" $token "* ]] && return 0
  for prefix in $WRITE_PREFIXES; do
    [[ "$token" == "$prefix"* ]] && return 0
  done
  return 1
}

## Check the tokens that follow a gcx command word.
check_gcx_args() {
  local token
  for token in "$@"; do
    token="$(strip_quotes "$token")"
    case "$token" in
    --force | --force=*) block "'--force' skips the confirmation of destructive gcx commands" ;;
    esac
    if [[ "$token" =~ ^[a-z][a-z0-9-]*$ ]] && is_write_token "$token"; then
      block "'gcx ... $token' changes state in Grafana Cloud"
    fi
  done
}

## Check one simple command (no ; | & separators). Finds the command word after env assignments and
## wrappers. A token that starts with a quote and is gcx (e.g. bash -c "gcx ...") counts as well.
check_segment() {
  local -a tokens
  read -r -a tokens <<<"$1"
  local i=0
  local in_command_position=1
  local token stripped

  while ((i < ${#tokens[@]})); do
    token="${tokens[$i]}"
    stripped="$(strip_quotes "$token")"
    i=$((i + 1))

    if [[ "${stripped##*/}" == "gcx" ]] && { ((in_command_position)) || [[ "$token" == [\"\']* ]]; }; then
      check_gcx_args "${tokens[@]:$i}"
      return 0
    fi

    if ((in_command_position)); then
      if [[ "$token" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || [[ "$WRAPPERS" == *" $token "* ]] || [[ "$token" == -* ]] || [[ "$token" =~ ^[0-9]+[smhd]?$ ]]; then
        continue
      fi
      if [[ "$token" == "bash" || "$token" == "sh" || "$token" == "zsh" ]]; then
        continue
      fi
      in_command_position=0
    fi
  done
  return 0
}

if ! command -v jq >/dev/null 2>&1; then
  block "jq is not installed, so the command cannot be inspected"
fi

COMMAND="$(jq -r '.tool_input.command // ""')"

## Fast path: the command does not mention gcx at all.
[[ "$COMMAND" == *gcx* ]] || exit 0

if [[ "$COMMAND" == *GCX_AUTO_APPROVE* ]]; then
  block "GCX_AUTO_APPROVE skips the confirmation of destructive gcx commands"
fi

## Split the command line into simple commands at ; & | ( ) ` $ and newlines.
while IFS= read -r segment; do
  check_segment "$segment"
done < <(tr ';&|()`$' '[\n*]' <<<"$COMMAND")

exit 0
