# shellcheck shell=bash
# What kind of session a hook runs in; sourced by the hooks.
#
# tt_noninteractive: whether the session is a non-interactive one (#5),
# `claude -p` or `claude --print`. A script starts those for a one-off answer,
# often many in a row, and reporting them made each answer a suggested time
# entry of its own although no one was working: 96 in one afternoon from a
# script that ran `claude -p` per request.
#
# Claude Code gives a hook nothing about its mode in the hook's input. It sets
# CLAUDE_CODE_ENTRYPOINT=sdk-cli for a print session, but one started from
# inside another session (a script run by the agent's shell tool) inherits
# that session's value, claude-vscode say, and so looks interactive. What
# does not lie is the Claude process that runs the hook: the nearest `claude`
# among the hook's ancestors, one or two levels up behind the shell that runs
# the hook's command, was started with -p or --print or was not. The search
# stops at the first Claude process, so the interactive session a script was
# started from never counts for it.
#
# Without ps, or with no Claude process close above, the session counts as
# interactive: reported, as before. Needs bash 3.2 or later and ps, which
# Linux and macOS both have.
tt_noninteractive() {
  [ "${CLAUDE_CODE_ENTRYPOINT:-}" = sdk-cli ] && return 0
  local pid=$PPID depth=0 words word
  while [ "$depth" -lt 4 ] && [ -n "$pid" ] && [ "$pid" -gt 1 ]; do
    # The parent's id, then the command line, split on blanks: a quoted
    # argument with a blank in it comes apart, which only matters if it
    # holds a lone -p.
    read -r -a words <<<"$(ps -o ppid=,args= -p "$pid" 2>/dev/null)"
    [ "${#words[@]}" -ge 2 ] || return 1
    # Claude itself, or Claude run by an interpreter: `node …/claude -p`.
    if tt_is_claude "${words[1]}" || tt_is_claude "${words[2]:-}"; then
      for word in "${words[@]:2}"; do
        case "$word" in
          -p | --print) return 0 ;;
        esac
      done
      return 1
    fi
    pid="${words[0]}"
    depth=$((depth + 1))
  done
  return 1
}

# Whether the program $1 is Claude Code: named claude, wherever it lives.
tt_is_claude() {
  [ "${1##*/}" = claude ]
}
