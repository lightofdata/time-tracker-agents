# shellcheck shell=bash
# Helpers for the tests: a temporary home and fake server per test, and a few
# assertions. Sourced by run.sh; each test is a function named test_*.
#
# The variables set here are read by the test files, which shellcheck checks
# one at a time:
# shellcheck disable=SC2034

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$ROOT/claude/scripts/tt-heartbeat.sh"
CONNECT="$ROOT/claude/bin/tt-connect"
REPORT="$ROOT/claude/bin/tt-report"
REPORTING="$ROOT/claude/bin/tt-reporting"
REPORT_NOTE="$ROOT/claude/scripts/tt-report-note.sh"
# The bash the scripts run under. CI sets /bin/bash on macOS, which is 3.2:
# the oldest the scripts must run on, and what a Mac without Homebrew has.
SCRIPT_BASH="${TEST_BASH:-bash}"

setup() {
  T="$(mktemp -d)"
  mkdir -p "$T/home" "$T/server"
  python3 "$ROOT/tests/fake_server.py" "$T/server" 2>"$T/server.log" &
  SERVER_PID=$!
  local _
  for _ in $(seq 1 150); do
    [ -f "$T/server/port" ] && break
    sleep 0.1
  done
  if [ ! -f "$T/server/port" ]; then
    # Every test would fail the same way, and misleadingly: say why, once.
    printf 'The fake server did not start in 15 s:\n%s\n' "$(cat "$T/server.log")" >&2
    # It may still be starting: stop it, so the run leaves nothing behind.
    teardown
    exit 1
  fi
  PORT="$(cat "$T/server/port")"
  BASE="http://127.0.0.1:$PORT/functions/v1"
}

teardown() {
  kill "$SERVER_PID" 2>/dev/null
  wait "$SERVER_PID" 2>/dev/null
  rm -rf "$T"
}

fail() {
  printf '    %s\n' "$*" >&2
  return 1
}

assert_eq() { # actual expected [what]
  [ "$1" = "$2" ] || fail "${3:-value}: expected [$2], got [$1]"
}

assert_contains() { # haystack needle [what]
  case "$1" in
    *"$2"*) ;;
    *) fail "${3:-text} does not contain [$2]: [$1]" ;;
  esac
}

assert_not_contains() { # haystack needle [what]
  case "$1" in
    *"$2"*) fail "${3:-text} contains [$2]" ;;
  esac
}

mode_of() { # file: its permissions, e.g. 600
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"
}

# A field of each request (or of each heartbeat sent), one per line, read with
# python3 so the tests do not trust the scripts' own JSON handling.
requests() { # python expression over r, the request
  [ -f "$T/server/requests.jsonl" ] || return 0
  python3 -c '
import json, sys
for line in open(sys.argv[1]):
    r = json.loads(line)
    print(eval(sys.argv[2]))
' "$T/server/requests.jsonl" "$1"
}

heartbeats() { # python expression over h, a heartbeat
  [ -f "$T/server/requests.jsonl" ] || return 0
  python3 -c '
import json, sys
for line in open(sys.argv[1]):
    for h in json.loads(line)["body"]["heartbeats"]:
        print(eval(sys.argv[2]))
' "$T/server/requests.jsonl" "$1"
}

lines() { # file: its line count, 0 when it does not exist
  if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else echo 0; fi
}

# as_claude [flag...] -- command...: runs the command, with this stdin, from a
# stand-in Claude Code process started with the flags, through a shell as
# Claude Code runs a hook's command. The hooks look among their ancestors for
# that process, to tell a `claude -p` session from an interactive one.
as_claude() {
  local flags=()
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do
    flags+=("$1")
    shift
  done
  shift
  mkdir -p "$T/bin"
  # shellcheck disable=SC2016 # expanded by the stand-in, not here
  printf '%s\n' '#!/bin/sh' '/bin/sh -c "$TT_TEST_RUN"' >"$T/bin/claude"
  TT_TEST_RUN="$(printf '%q ' "$@")" /bin/sh "$T/bin/claude" ${flags[@]+"${flags[@]}"}
}
