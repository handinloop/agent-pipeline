#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# spec-pin.yml: a head commit another open pull request shares fails the check when either
# is an agent's branch (a commit's checks and statuses count for every PR at it).
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/spec-pin.yml
step="Pin the spec"
SHA=0123456789abcdef0123456789abcdef01234567
export GH_TOKEN=t HEAD_REPO=o/r HEAD_SHA=$SHA PR=9 SPEC_DIR=docs/specs BRANCH=agent/issue-5
pr() { # $1 number, $2 head branch, $3 state
  printf '{"number":%s,"state":"%s","head":{"ref":"%s","sha":"%s"}}' "$1" "${3:-open}" "$2" "$SHA"
}
pin() { # $1 the PRs at the commit (JSON array)
  fx "repos/o/r/commits/$SHA/pulls" "$1"
  fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  run_step "$wf" "$step"
}

new_case; pin "[$(pr 9 agent/issue-5)]"
expect "agent PR alone at its commit: passes (not approved yet)" '[ "$rc" = 0 ] && grep -q "Not approved yet" "$T/stdout"'

new_case; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy)]"
expect "agent PR sharing its commit: fails, naming the other" '[ "$rc" = 1 ] && grep -q "#12" "$T/stdout"'

new_case; BRANCH=alice/copy; PR=12; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy)]"
expect "a person's PR at an agent PR's commit: fails" '[ "$rc" = 1 ] && grep -q "#9" "$T/stdout"'

new_case; BRANCH=alice/a; PR=12; pin "[$(pr 12 alice/a),$(pr 13 bob/b)]"
expect "two people's PRs sharing a commit: passes (no agent)" '[ "$rc" = 0 ]'
BRANCH=agent/issue-5; PR=9

new_case; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy closed)]"
expect "a closed PR at the commit doesn't count: passes" '[ "$rc" = 0 ]'

new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'; run_step "$wf" "$step"
expect "the PRs at the commit can't be listed: fails closed" '[ "$rc" = 1 ] && grep -q "re-run this check" "$T/stdout"'

new_case; HEAD_REPO=someone/fork; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy)]"
expect "a fork's PR: passes, as before" '[ "$rc" = 0 ]'
HEAD_REPO=o/r

[ "$fail" = 0 ] && echo "spec-pin: all cases pass"
exit "$fail"
