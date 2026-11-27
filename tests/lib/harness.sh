#!/usr/bin/env bash
# shellcheck disable=SC2034  # rc, fail, T, FX and CALLS are read by the test that sources this
# Shared helpers for the step tests: run one workflow step's `run:` script offline, with
# tests/lib/gh standing in for the gh CLI. Source this file.
#   new_case                     a fresh $T (RUNNER_TEMP), $FX (fixtures) and $CALLS
#   fx <key> <json>              a fixture for tests/lib/gh (key: API path or `pr_list`)
#   fx_exit <key> <code>         the exit code tests/lib/gh answers that key with
#   run_step <workflow> <step> [dir]  runs the step in $T/work[/dir] with GITHUB_* set; exit code in $rc
#   writes                       the logged writes, one JSON object per line
#   expect <description> <cond>  record a failure unless the bash condition holds
lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$lib/../.." && pwd)"
fail=0
new_case() {
  T=$(mktemp -d); FX="$T/fixtures"; CALLS="$T/calls.jsonl"
  mkdir -p "$FX" "$T/work" "$T/bin"; : > "$CALLS"
  ln -s "$lib/gh" "$T/bin/gh"
}
fx() { printf '%s' "$2" > "$FX/$(printf '%s' "$1" | sed 's/[^A-Za-z0-9._-]/_/g').json"; }
fx_exit() { printf "%s" "$2" > "$FX/$(printf "%s" "$1" | sed "s/[^A-Za-z0-9._-]/_/g").exit"; }
run_step() {
  python3 "$lib/step.py" "$root/$1" "$2" > "$T/step.sh" || { fail=1; rc=99; return; }
  set +e
  (cd "$T/work/${3:-}" && PATH="$T/bin:$PATH" GH_FIXTURES="$FX" GH_CALLS="$CALLS" RUNNER_TEMP="$T" \
    GITHUB_REPOSITORY=o/r GITHUB_SERVER_URL=https://github.example GITHUB_RUN_ID=7 GITHUB_RUN_ATTEMPT=1 \
    GITHUB_OUTPUT="$T/output" GITHUB_STEP_SUMMARY="$T/summary" bash -e "$T/step.sh") < /dev/null > "$T/stdout" 2>&1
  rc=$?
  set -e
}
writes() { cat "$CALLS"; }
expect() {
  if ! eval "$2"; then
    echo "FAIL: $1"; echo "  condition: $2"; echo "  step output:"; sed 's/^/    /' "$T/stdout"
    echo "  writes:"; sed 's/^/    /' "$CALLS"; fail=1
  fi
}
