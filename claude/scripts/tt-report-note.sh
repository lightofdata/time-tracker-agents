#!/usr/bin/env bash
# Claude Code SessionStart hook: asks the agent to report its work, where the
# user switched work reporting on (tt-reporting on). Otherwise it prints
# nothing.
#
# Claude Code adds a SessionStart hook's output to the conversation, which is
# the point here and the reason tt-heartbeat.sh prints nothing: this is the
# one deliberate exception, kept to two lines, since it is in every session.
#
# Not in a non-interactive session (`claude -p`), which tt-heartbeat.sh does
# not report: there the note would only reach a script's prompt. Unless the
# user asked for those to be reported too (TT_REPORT_NONINTERACTIVE=1).
#
# It always exits 0 and never prints an error: a failure here only means the
# agent is not asked.

exec 2>/dev/null
set +eu

config_file="${TT_HOOK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/time-tracker/agent-hook.env}"

# Setting $1, exported or from the config file. Read, never run, as
# tt-heartbeat.sh reads the same file.
setting() {
  local value
  value="${!1:-}"
  if [ -z "$value" ] && [ -f "$config_file" ]; then
    value="$(sed -nE 's/^[[:space:]]*(export[[:space:]]+)?'"$1"'=//p' "$config_file" |
      tail -n 1 | tr -d "\r\"' ")"
  fi
  printf '%s' "$value"
}

[ "$(setting TT_REPORT_WORK)" = 1 ] || exit 0

# shellcheck source=claude/scripts/tt-session.sh
. "$(dirname "$0")/tt-session.sh" &&
  [ "$(setting TT_REPORT_NONINTERACTIVE)" != 1 ] &&
  tt_noninteractive &&
  exit 0

printf '%s\n' \
  "Time Tracker records this session's time for the user's timesheet." \
  "When you know which issue the work is for, when the work moves to another repository, and each time you finish a piece of work, report it with the time-tracker:report skill."
exit 0
