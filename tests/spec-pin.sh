#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# spec-pin.yml: a head commit another open pull request shares fails the check when either
# is an agent's branch in this repository (a commit's checks and statuses count for every
# PR at it), forks included.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/spec-pin.yml
step="Pin the spec"
SHA=0123456789abcdef0123456789abcdef01234567
export GH_TOKEN=t HEAD_REPO=o/r HEAD_SHA=$SHA PR=9 SPEC_DIR=docs/specs BRANCH=agent/issue-5
pr() { # $1 number, $2 head branch, $3 state, $4 head repository
  printf '{"number":%s,"state":"%s","head":{"ref":"%s","sha":"%s","repo":{"full_name":"%s"}}}' "$1" "${3:-open}" "$2" "$SHA" "${4:-o/r}"
}
pin() { # $1 the PRs at the commit (JSON array); $2 this PR's own state
  fx "repos/o/r/commits/$SHA/pulls?per_page=100" "$1"
  fx "repos/o/r/pulls/$PR" "{\"state\":\"${2:-open}\"}"
  fx "repos/o/r/issues/5/comments?per_page=100" '[]'
  run_step "$wf" "$step"
}

new_case; pin "[$(pr 9 agent/issue-5)]"
expect "agent PR alone at its commit: passes (not approved yet)" '[ "$rc" = 0 ] && grep -q "Not approved yet" "$T/stdout"'

new_case; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy)]"
expect "agent PR sharing its commit: fails, naming the other, saying which PR to re-run" '[ "$rc" = 1 ] && grep -q "#12" "$T/stdout" && grep -q "re-run spec / pin on the agent" "$T/stdout"'

new_case; BRANCH=alice/copy; PR=12; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy)]"
expect "a person's PR at an agent PR's commit: fails" '[ "$rc" = 1 ] && grep -q "#9" "$T/stdout"'

new_case; BRANCH=copy; PR=12; HEAD_REPO=mallory/fork; pin "[$(pr 9 agent/issue-5),$(pr 12 copy open mallory/fork)]"
expect "a fork's PR at an agent PR's commit: fails too" '[ "$rc" = 1 ] && grep -q "#9" "$T/stdout"'

new_case; BRANCH=agent/issue-5; PR=12; HEAD_REPO=mallory/fork; pin "[$(pr 12 agent/issue-5 open mallory/fork),$(pr 13 bob/b)]"
expect "a fork's branch named agent/issue-5 isn't an agent's: passes" '[ "$rc" = 0 ]'

new_case; BRANCH=alice/a; PR=12; HEAD_REPO=o/r; pin "[$(pr 12 alice/a),$(pr 13 bob/b)]"
expect "two people's PRs sharing a commit: passes (no agent)" '[ "$rc" = 0 ]'

new_case; BRANCH=alice/copy; PR=12; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy closed)]" closed
expect "a closed copy's re-run: passes, nothing to protect" '[ "$rc" = 0 ] && grep -q "is closed" "$T/stdout"'
BRANCH=agent/issue-5; PR=9; HEAD_REPO=o/r

new_case; pin "[$(pr 9 agent/issue-5),$(pr 12 alice/copy closed)]"
expect "a closed PR at the commit doesn't count: passes" '[ "$rc" = 0 ]'

new_case; fx "repos/o/r/pulls/9" '{"state":"open"}'; fx "repos/o/r/issues/5/comments?per_page=100" '[]'; run_step "$wf" "$step"
expect "the PRs at the commit can't be listed: fails closed" '[ "$rc" = 1 ] && grep -q "re-run this check" "$T/stdout"'

# An approved spec: the PR head is fetched, with the job's token (a private repository
# refuses an anonymous fetch), and the unchanged spec passes.
new_case
o="$T/origin.git"; w="$T/work"; git init -q --bare "$o"; git -C "$w" init -q -b main
mkdir -p "$w/docs/specs"; echo "# Spec: #5" > "$w/docs/specs/issue-5.md"
git -C "$w" add docs && git -C "$w" -c user.name=t -c user.email=t@t commit -q -m spec
git -C "$w" remote add origin "$o"; git -C "$w" -c push.negotiate=false push -q origin HEAD:refs/pull/9/head
blob=$(git -C "$w" rev-parse HEAD:docs/specs/issue-5.md)
fx "repos/o/r/commits/$SHA/pulls?per_page=100" "[$(pr 9 agent/issue-5)]"
fx "repos/o/r/pulls/$PR" '{"state":"open"}'
fx "repos/o/r/issues/5/comments?per_page=100" "[{\"user\":{\"login\":\"github-actions[bot]\"},\"created_at\":\"t\",\"updated_at\":\"t\",\"body\":\"<!-- agent:spec-approved v1 sha=$SHA blob=$blob -->\"}]"
run_step "$wf" "$step"
expect "approved and unchanged: passes, fetched with the job's token" '[ "$rc" = 0 ] && grep -q "the one a person approved" "$T/stdout" && fetched_with_token'

[ "$fail" = 0 ] && echo "spec-pin: all cases pass"
exit "$fail"
