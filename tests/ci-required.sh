#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# ci-required.yml: one status from every run of the listed CI workflows on a commit.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/ci-required.yml
step="Set the status"
SHA=0123456789abcdef0123456789abcdef01234567
export GH_TOKEN=t SHA CONTEXT=ci-required WORKFLOWS='["ci","lint"]'
run() { printf '{"name":"%s","status":"%s","conclusion":%s,"created_at":"%s"}' "$1" "$2" "$3" "${4:-2026-11-28T00:00:00Z}"; }
status() { # $1 the runs on the commit
  fx "repos/o/r/actions/runs?head_sha=$SHA&per_page=100" "{\"workflow_runs\":[$1]}"
  run_step "$wf" "$step"
}
posted() { jq -r 'select(.args | index("repos/o/r/statuses/'"$SHA"'")) | .args[] | select(startswith("state="))' "$CALLS"; }

new_case; status "$(run ci completed '"success"'),$(run lint completed '"skipped"')"
expect "all passed or skipped: success" '[ "$(posted)" = state=success ]'

new_case; status "$(run ci completed '"success"'),$(run lint in_progress null)"
expect "one still running: pending" '[ "$(posted)" = state=pending ]'

new_case; status "$(run ci completed '"failure"'),$(run lint completed '"success"')"
expect "one failed: failure, naming it" '[ "$(posted)" = state=failure ] && grep -q "failed: ci" "$CALLS"'

new_case; status "$(run ci completed '"cancelled"')"
expect "cancelled counts as failed" '[ "$(posted)" = state=failure ]'

new_case; status "$(run ci completed '"cancelled"' 2026-11-28T00:00:00Z),$(run ci completed '"success"' 2026-11-28T00:05:00Z)"
expect "a cancelled run a later run superseded doesn't count" '[ "$(posted)" = state=success ]'

new_case; status "$(run ci completed '"success"' 2026-11-28T00:00:00Z),$(run ci completed '"cancelled"' 2026-11-28T00:05:00Z)"
expect "the latest run cancelled still counts" '[ "$(posted)" = state=failure ]'

new_case; status "$(run ci completed '"failure"' 2026-11-28T00:00:00Z),$(run ci completed '"success"' 2026-11-28T00:05:00Z)"
expect "a failed run still counts after a later success" '[ "$(posted)" = state=failure ]'

new_case; status "$(run ci completed '"success"'),$(run ci completed '"failure"')"
expect "an older failing run of the same workflow still counts" '[ "$(posted)" = state=failure ]'

new_case; status "$(run ci completed '"success"'),$(run deploy completed '"failure"')"
expect "unlisted workflows are ignored" '[ "$(posted)" = state=success ]'

new_case; WORKFLOWS='ci'; status "$(run ci completed '"success"')"
expect "a workflows input that isn't a JSON array: red, nothing posted" '[ "$rc" != 0 ] && [ -z "$(posted)" ]'
WORKFLOWS='["ci","lint"]'

[ "$fail" = 0 ] && echo "ci-required: all cases pass"
exit "$fail"
