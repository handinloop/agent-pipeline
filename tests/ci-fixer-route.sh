#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# ci-fixer.yml's route step: the attempt budget is the router App's `agent:ci-fix` labels on
# the issue since the last admin or maintainer's Agent-Fix-Reset (#7), not commit subjects.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/ci-fixer.yml
step="Route the failure"
export BRANCH=agent/issue-5 PR=9 DEFAULT=main MAX_ATTEMPTS=3 RUN_ID=77 RUN_URL=https://github.example/o/r/actions/runs/77 \
  GH_TOKEN=t ROUTER_TOKEN=rt ROUTER_BOT='router[bot]' HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=true HAS_ROUTER_KEY=true
repo() { # a checkout whose origin has the agent branch; TESTED is its head
  local o="$T/origin.git" w="$T/work"
  git init -q --bare "$o"
  git -C "$w" init -q -b main
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  git -C "$w" remote add origin "$o"
  git -C "$w" -c push.negotiate=false push -q origin main
  git -C "$w" checkout -q -b "$BRANCH"
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "${1:-work}"
  git -C "$w" -c push.negotiate=false push -q origin "$BRANCH"
  git -C "$w" fetch -q origin
  TESTED=$(git -C "$w" rev-parse HEAD); export TESTED
}
label_event() { # $1 actor, $2 time
  printf '{"event":"labeled","label":{"name":"agent:ci-fix"},"actor":{"login":"%s"},"created_at":"%s"}' "$1" "$2"
}
route() { # $1 the issue's label events (a JSON array), $2 its comments
  fx "pr_view" '{"labels":[]}'
  [ -e "$FX/issue_view.json" ] || fx "issue_view" '{"labels":[]}'
  fx "repos/o/r/issues/5/events?per_page=100" "$1"
  fx "repos/o/r/issues/5/comments?per_page=100" "${2:-[]}"
  run_step "$wf" "$step"
}
go_on() { grep -qx "go=true" "$T/output" 2> /dev/null; }
labelled() { jq -e 'select(.args[0:3] == ["issue","edit","5"] and (.args | index("--add-label")) and (.args | index("agent:ci-fix")))' "$CALLS" > /dev/null; }

# First attempt: runs, and the router labels the issue agent:ci-fix (off, then on).
new_case; repo
route '[]'
expect "first attempt: goes, and is recorded" '[ "$rc" = 0 ] && go_on && labelled'
expect "the branch is fetched with the job's token, not anonymously" 'fetched_with_token'

# Two recorded attempts: a third still goes.
new_case; repo
route "[$(label_event 'router[bot]' 2026-11-01T00:00:00Z),$(label_event 'router[bot]' 2026-11-02T00:00:00Z)]"
expect "two attempts: the third goes" 'go_on'

# Three: budget spent, the PR is blocked, nothing runs, nothing new recorded.
new_case; repo
route "[$(label_event 'router[bot]' 2026-11-01T00:00:00Z),$(label_event 'router[bot]' 2026-11-02T00:00:00Z),$(label_event 'router[bot]' 2026-11-03T00:00:00Z)]"
expect "three attempts: blocked" '! go_on && grep -q needs-human:blocked "$CALLS" && grep -q "after 3 agent fix attempts" "$CALLS" && ! labelled'

# Commits that skip the fix(ci): prefix no longer escape the budget: it isn't read at all.
new_case; repo "made tests pass"
route "[$(label_event 'router[bot]' 2026-11-01T00:00:00Z),$(label_event 'router[bot]' 2026-11-02T00:00:00Z),$(label_event 'router[bot]' 2026-11-03T00:00:00Z)]"
expect "no prefix: still counted by label events" '! go_on && grep -q needs-human:blocked "$CALLS"'

# Labels from anyone but the router App don't count, the builder's included.
new_case; repo
route "[$(label_event 'builder[bot]' 2026-11-01T00:00:00Z),$(label_event alice 2026-11-02T00:00:00Z),$(label_event 'builder[bot]' 2026-11-03T00:00:00Z)]"
expect "others' labels: not counted" 'go_on'

# An admin's Agent-Fix-Reset starts the count again; a write-role one doesn't.
new_case; repo
fx "repos/o/r/collaborators/admin1/permission" '{"role_name":"admin"}'
route "[$(label_event 'router[bot]' 2026-11-01T00:00:00Z),$(label_event 'router[bot]' 2026-11-02T00:00:00Z),$(label_event 'router[bot]' 2026-11-03T00:00:00Z)]" \
  '[{"body":"Agent-Fix-Reset","user":{"login":"admin1"},"created_at":"2026-11-04T00:00:00Z","updated_at":"2026-11-04T00:00:00Z"}]'
expect "admin reset: goes again" 'go_on'
new_case; repo
fx "repos/o/r/collaborators/bob/permission" '{"role_name":"write"}'
route "[$(label_event 'router[bot]' 2026-11-01T00:00:00Z),$(label_event 'router[bot]' 2026-11-02T00:00:00Z),$(label_event 'router[bot]' 2026-11-03T00:00:00Z)]" \
  '[{"body":"Agent-Fix-Reset","user":{"login":"bob"},"created_at":"2026-11-04T00:00:00Z","updated_at":"2026-11-04T00:00:00Z"}]'
expect "write-role reset: still blocked" '! go_on && grep -q needs-human:blocked "$CALLS"'

# The label can't be added (not created yet): red, and the agent doesn't run uncounted.
new_case; repo
GH_FAIL_WRITES='--add-label agent:ci-fix' route '[]'
expect "label missing: red, no go" '[ "$rc" != 0 ] && ! go_on && grep -q "create-labels" "$T/stdout"'

# The label is still on the issue from the last attempt: it comes off first, then on.
new_case; repo; fx "issue_view" '{"labels":[{"name":"agent:ci-fix"}]}'
route '[]'
expect "label already on: removed, then added" 'go_on && [ "$(grep -n -- "--remove-label" "$CALLS" | cut -d: -f1)" -lt "$(grep -n -- "--add-label" "$CALLS" | cut -d: -f1)" ]'
# ... and if it can't come off, no attempt runs uncounted.
new_case; repo; fx "issue_view" '{"labels":[{"name":"agent:ci-fix"}]}'
GH_FAIL_WRITES='--remove-label agent:ci-fix' route '[]'
expect "label stuck on: red, no go, not added" '[ "$rc" != 0 ] && ! go_on && ! labelled'

[ "$fail" = 0 ] && echo "ci-fixer route: all cases pass"
exit "$fail"
