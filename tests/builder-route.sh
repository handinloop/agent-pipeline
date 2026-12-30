#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# builder.yml's route step: recording a person's approval of the spec (agent:build), and
# refusing one the branch may have moved under, including a push in the label's own second.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/builder.yml
step="Record the approval"
export EVENT=issues ISSUE=5 SENDER=admin1 SPEC_DIR=docs/specs HAS_OAUTH=true HAS_KEY=false HAS_BUILDER_KEY=true HAS_ROUTER_KEY=true GH_TOKEN=t BRANCH='' PR=''
repo() { # origin has agent/issue-5 with the spec; SHA is its head
  local o="$T/origin.git" w="$T/work"
  git init -q --bare "$o"
  git -C "$w" init -q -b main
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  git -C "$w" remote add origin "$o"
  git -C "$w" -c push.negotiate=false push -q origin main
  git -C "$w" checkout -q -b agent/issue-5
  mkdir -p "$w/docs/specs"; echo "# Spec: #5" > "$w/docs/specs/issue-5.md"
  git -C "$w" add docs && git -C "$w" -c user.name=t -c user.email=t@t commit -q -m spec
  git -C "$w" -c push.negotiate=false push -q origin agent/issue-5
  git -C "$w" checkout -q main
  SHA=$(git -C "$w" rev-parse agent/issue-5)
}
approve() { # $1 the branch's last push time, $2 the label's time, $3 the sender's role, $4 the push's head
  fx "repos/o/r/collaborators/$SENDER/permission" "{\"role_name\":\"${3:-admin}\"}"
  fx "repos/o/r/issues/5/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"agent:build\"},\"actor\":{\"login\":\"$SENDER\"},\"created_at\":\"$2\"}]"
  fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" "[{\"after\":\"${4:-$SHA}\",\"timestamp\":\"$1\"}]"
  [ -e "$FX/issue_view.json" ] || fx "issue_view" '{"state":"OPEN","labels":[]}'
  [ -e "$FX/pr_list.json" ] || fx "pr_list" '[]'
  run_step "$wf" "$step"
}
recorded() { jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q '^<!-- agent:spec-approved v1 sha='"$SHA"; }
refused() { # $1 the reason the refusal must give
  [ "$rc" = 0 ] && grep -qx go=false "$T/output" \
    && jq -r 'select(.args[0:2] == ["issue","comment"]) | .stdin' "$CALLS" | grep -q "Build not started:.*$1"; }

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "push before the label: approved, recorded with the head" '[ "$rc" = 0 ] && recorded && grep -qx go=true "$T/output"'
expect "the branch is fetched with the job's token, not anonymously" 'fetched_with_token'

new_case; repo
approve 2026-11-27T10:05:00Z 2026-11-27T10:05:00Z
expect "push in the label's own second: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:06:00Z 2026-11-27T10:05:00Z
expect "push after the label: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z write
expect "write role: refused, label taken back" 'refused "role: write" && ! recorded && grep -q "remove-label\", \"agent:build" "$CALLS"'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z maintain
expect "maintain role: approved" 'recorded'

new_case; repo
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z admin 0123456789abcdef0123456789abcdef01234567
expect "last push isn't the branch's head: refused as changed" 'refused "changed after" && ! recorded'

new_case; repo
approve 2026-11-27T10:05:00.500Z 2026-11-27T10:05:00Z
expect "fractional push in the label's second: still refused" 'refused "changed after" && ! recorded'

new_case; repo
fx "repos/o/r/collaborators/$SENDER/permission" '{"role_name":"admin"}'
fx "repos/o/r/issues/5/events?per_page=100" '[]'; fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" '[]'
fx "issue_view" '{"state":"OPEN","labels":[]}'; fx "pr_list" '[]'; run_step "$wf" "$step"
expect "no label event or push in the logs: refused (fails closed)" 'refused "couldn.t confirm" && ! recorded'

# A re-added agent:build on work already built: refused, unless something is blocked.
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"needs-human:review"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "already built (at the merge gate): refused" 'refused "already built: its pull request is at .needs-human:review." && ! recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"agent:qa"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "already built (in QA): refused" 'refused "already built" && ! recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"needs-human:review"},{"name":"needs-human:blocked"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "built but the PR is blocked: a restart, approved" 'recorded'
new_case; repo; fx "issue_view" '{"state":"OPEN","labels":[{"name":"needs-human:blocked"}]}'; fx "pr_list" '[{"isCrossRepository":false,"labels":[{"name":"agent:qa"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "built but the issue is blocked: a restart, approved" 'recorded'
new_case; repo; fx "pr_list" '[{"isCrossRepository":true,"labels":[{"name":"needs-human:review"}]}]'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "a fork's PR at the merge gate doesn't count: approved" 'recorded'
new_case; repo; fx "issue_view" '{"state":"CLOSED","labels":[]}'
approve 2026-11-27T10:00:00Z 2026-11-27T10:05:00Z
expect "closed issue: refused" 'refused "is closed" && ! recorded'

# allow:risk-2 on the issue reaches the build job as allow2, only when the last person to add
# it is an admin or maintainer.
override() { # $1 who added allow:risk-2 last, $2 their role; $3 "off" if the label isn't on now
  local labels='[{"name":"allow:risk-2"}]'
  [ "${3:-}" != off ] || labels='[]'
  fx "issue_view" "{\"state\":\"OPEN\",\"labels\":$labels}"; fx "pr_list" '[]'
  fx "repos/o/r/collaborators/$SENDER/permission" '{"role_name":"admin"}'
  fx "repos/o/r/collaborators/$1/permission" "{\"role_name\":\"$2\"}"
  fx "repos/o/r/issues/5/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"allow:risk-2\"},\"actor\":{\"login\":\"$1\"},\"created_at\":\"2026-11-27T10:04:00Z\"},
    {\"event\":\"labeled\",\"label\":{\"name\":\"agent:build\"},\"actor\":{\"login\":\"$SENDER\"},\"created_at\":\"2026-11-27T10:05:00Z\"}]"
  fx "repos/o/r/activity?ref=refs/heads/agent/issue-5&per_page=1" "[{\"after\":\"$SHA\",\"timestamp\":\"2026-11-27T10:00:00Z\"}]"
  run_step "$wf" "$step"
}
new_case; repo; override maint1 maintain
expect "allow:risk-2 from a maintainer: the build gets the override" '[ "$rc" = 0 ] && recorded && grep -qx allow2=true "$T/output"'
new_case; repo; override bob write
expect "allow:risk-2 from a write role: approved, but no override" 'recorded && grep -qx allow2=false "$T/output"'
new_case; repo; override maint1 maintain off
expect "allow:risk-2 taken off again: no override" 'recorded && grep -qx allow2=false "$T/output"'

# A merge round: an admin or maintainer labels the PR `resolve-conflict`.
mrepo() { # origin: main and agent/issue-5 (with the spec) both change a.txt; $1 also changes a workflow on main
  local o="$T/origin.git" w="$T/work" c=(-c user.name=t -c user.email=t@t)
  git init -q --bare "$o"
  git -C "$w" init -q -b main; echo base > "$w/a.txt"
  git -C "$w" add a.txt; git -C "$w" "${c[@]}" commit -q -m base
  git -C "$w" remote add origin "$o"; git -C "$w" -c push.negotiate=false push -q origin main
  git -C "$w" checkout -q -b agent/issue-5
  mkdir -p "$w/docs/specs"; echo "# Spec: #5" > "$w/docs/specs/issue-5.md"; echo branch > "$w/a.txt"
  git -C "$w" add -A && git -C "$w" "${c[@]}" commit -q -m spec
  git -C "$w" -c push.negotiate=false push -q origin agent/issue-5
  SHA=$(git -C "$w" rev-parse agent/issue-5)
  git -C "$w" checkout -q main; echo main > "$w/a.txt"
  if [ "${1:-}" = workflow ]; then mkdir -p "$w/.github/workflows"; echo "name: ci" > "$w/.github/workflows/ci.yml"; fi
  git -C "$w" add -A; git -C "$w" "${c[@]}" commit -q -m main2; git -C "$w" -c push.negotiate=false push -q origin main
  MAIN=$(git -C "$w" rev-parse main)
}
merge_round() { # $1 the sender's role; $2 "norecord" for no approval record
  local rec='[]'
  [ "${2:-}" = norecord ] || rec="[{\"user\":{\"login\":\"github-actions[bot]\"},\"created_at\":\"t\",\"updated_at\":\"t\",\"body\":\"<!-- agent:spec-approved v1 sha=$SHA blob=b -->\"}]"
  fx "repos/o/r/collaborators/$SENDER/permission" "{\"role_name\":\"${1:-admin}\"}"
  fx "repos/o/r/issues/5/comments?per_page=100" "$rec"
  fx "issue_view" '{"state":"OPEN","labels":[]}'
  run_step "$wf" "$step"
}
mr_refused() { # $1 the reason the refusal must give: on the PR, the label off, green
  [ "$rc" = 0 ] && grep -qx go=false "$T/output" && label_off \
    && jq -r 'select(.args[0:3] == ["issue","comment","9"]) | .stdin' "$CALLS" | grep -q "Merge round not started:.*$1"; }
label_off() { grep -qF '"-X", "DELETE", "repos/o/r/issues/9/labels/resolve-conflict"' "$CALLS"; }
export EVENT=pull_request_target BRANCH=agent/issue-5 PR=9 PR_STATE=open DEFAULT=main ISSUE='' HEAD_REPO=o/r BASE=main

new_case; mrepo; merge_round admin
expect "merge round: accepted, the label off, main's commit handed on" '[ "$rc" = 0 ] && grep -qx go=true "$T/output" && label_off \
  && grep -qx "main=$MAIN" "$T/output" && grep -qx pr=9 "$T/output" && grep -qx n=5 "$T/output" && grep -qx "head=$SHA" "$T/output" \
  && grep -q "^task=Merge round on PR #9: merge .main. (at $MAIN)" "$T/output"'
expect "merge round: fetched with the job's token" 'fetched_with_token'
new_case; mrepo; merge_round write
expect "merge round: write role refused, on the PR" 'mr_refused "role: write"'
new_case; mrepo; merge_round admin norecord
expect "merge round: no approved spec, refused" 'mr_refused "no spec approval record on #5"'
new_case; mrepo workflow; merge_round maintain
expect "merge round: main brings a workflow change the builder can't push, refused" 'mr_refused "can.t push"'
new_case; mrepo; git -C "$T/work" -c push.negotiate=false push -q origin "+$MAIN:refs/heads/agent/issue-5"; merge_round admin
expect "merge round: the branch already has main, refused" 'mr_refused "nothing to merge"'
new_case; mrepo; BRANCH=agent/issue-5x merge_round admin
expect "merge round: an unexpected branch is told, not a red run" 'mr_refused "agent/issue-<n> branches only"'
new_case; mrepo; PR_STATE=closed merge_round admin
expect "merge round: a closed PR, refused" 'mr_refused "not open"'
new_case; mrepo; HEAD_REPO=mallory/r merge_round admin
expect "merge round: a branch in another repository is told, nothing fetched" 'mr_refused "in another repository" && [ ! -s "$T/fetches" ]'
new_case; mrepo; HEAD_REPO=mallory/r HAS_ROUTER_KEY=false merge_round admin
expect "merge round: a fork PR is told so before any missing secret" 'mr_refused "in another repository" && ! grep -q "^tell=" "$T/output"'
new_case; mrepo; BASE=release merge_round admin
expect "merge round: a PR into another branch is told" 'mr_refused "into .release."'
new_case; mrepo; HAS_ROUTER_KEY=false merge_round admin
expect "merge round: a missing key is said on the PR" 'grep -qx tell=9 "$T/output" && grep -qx setup=router-key "$T/output" && label_off'
new_case; mrepo; HAS_ROUTER_KEY=false merge_round triage
expect "merge round: a missing key isn't said to someone who can't start one" '! grep -q "^tell=" "$T/output" && mr_refused "role: triage"'

[ "$fail" = 0 ] && echo "builder route: all cases pass"
exit "$fail"
