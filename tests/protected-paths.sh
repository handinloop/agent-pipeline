#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# risk-tier.yml's protected-paths step: agent PRs, and a person's PR the builder App
# pushed to (#6), by the repository's activity log.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/risk-tier.yml
step="Check protected paths"
export PR=9 BASE=main DEFAULT=main HEAD_REPO=o/r AUTHOR=alice BOT='builder[bot]' R2=.claude/risk2-paths.txt \
  JIRA_BASE='' JIRA_USER='' JIRA_TOKEN='' GH_TOKEN=t
repo() { # $1 the path the PR changes; a checkout as the job has it: origin/main, and HEAD
  local w="$T/work"
  git -C "$w" init -q -b main
  git -C "$w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  mkdir -p "$w/.claude"; printf '^infra/\n' > "$w/.claude/risk2-paths.txt"
  git -C "$w" add .claude && git -C "$w" -c user.name=t -c user.email=t@t commit -q -m lists
  git -C "$w" update-ref refs/remotes/origin/main HEAD
  mkdir -p "$w/$(dirname "$1")"; echo x > "$w/$1"
  git -C "$w" add "$1" && git -C "$w" -c user.name=t -c user.email=t@t commit -q -m change
  HEAD_SHA=$(git -C "$w" rev-parse HEAD); export HEAD_SHA
}
log_key() { echo "repos/o/r/activity?ref=$(jq -rn --arg b "refs/heads/$BRANCH" '$b | @uri')&per_page=100"; }
activity() { # $1 who pushed the head; $2 an earlier pusher (optional)
  local a='[{"after":"'"$HEAD_SHA"'","actor":{"login":"'"$1"'"}}'
  [ -z "${2:-}" ] || a+=',{"after":"0000","actor":{"login":"'"$2"'"}}'
  fx "$(log_key)" "$a]"
}
check() { run_step "$wf" "$step"; }
blocked_comment() { jq -r 'select(.args[0:2] == ["pr","comment"]) | .stdin' "$CALLS"; }

# A person's PR changing a protected path, pushed by people only: passes (CODEOWNERS governs).
new_case; BRANCH=alice/fix; export BRANCH; repo infra/main.tf; activity alice
check
expect "person only: passes" '[ "$rc" = 0 ] && [ ! -s "$CALLS" ]'

# The builder App pushed to a person's branch: judged as an agent's, no override: fails.
new_case; BRANCH=alice/fix; repo infra/main.tf; activity alice 'builder[bot]'
fx "issue_view" '{"labels":[]}'
check
expect "builder reached: fails, asks for allow:risk-2 on the PR" '[ "$rc" = 1 ] && blocked_comment | grep -q "builder App pushed to this branch" && blocked_comment | grep -q "on this pull request"'

# ... and passes once an admin adds allow:risk-2 to the PR.
new_case; BRANCH=alice/fix; repo infra/main.tf; activity alice 'builder[bot]'
fx "issue_view" '{"labels":[{"name":"allow:risk-2"}]}'
fx "repos/o/r/issues/9/events?per_page=100" '[{"event":"labeled","label":{"name":"allow:risk-2"},"actor":{"login":"admin1"}}]'
fx "repos/o/r/collaborators/admin1/permission" '{"role_name":"admin"}'
check
expect "builder reached, admin's override on the PR: passes" '[ "$rc" = 0 ]'

# ... but not when someone with write added it.
new_case; BRANCH=alice/fix; repo infra/main.tf; activity alice 'builder[bot]'
fx "issue_view" '{"labels":[{"name":"allow:risk-2"}]}'
fx "repos/o/r/issues/9/events?per_page=100" '[{"event":"labeled","label":{"name":"allow:risk-2"},"actor":{"login":"bob"}}]'
fx "repos/o/r/collaborators/bob/permission" '{"role_name":"write"}'
check
expect "builder reached, write-role override: fails" '[ "$rc" = 1 ]'

# The activity log doesn't show the head's push yet: fail closed, asking for a re-run.
new_case; BRANCH=alice/fix; repo infra/main.tf
fx "$(log_key)" '[{"after":"0000","actor":{"login":"alice"}}]'
check
expect "head push not in the log: fails closed, re-run or push" '[ "$rc" = 1 ] && blocked_comment | grep -q "Re-run this check in a minute.*push a new commit"'

# The log can't be read: fail closed.
new_case; BRANCH=alice/fix; repo infra/main.tf
check
expect "log unreadable: fails closed" '[ "$rc" = 1 ] && blocked_comment | grep -q "activity log"'

# A person's PR that changes no protected path doesn't read the log at all.
new_case; BRANCH=alice/docs; repo docs/x.md
check
expect "no protected path: passes, log not read" '[ "$rc" = 0 ]'

# A person's PR into another branch that the builder reached is judged on its paths, not
# the agent PRs' base rule.
new_case; BRANCH=alice/fix; BASE=release; repo infra/main.tf; activity alice 'builder[bot]'
git -C "$T/work" update-ref refs/remotes/origin/release refs/remotes/origin/main
fx "issue_view" '{"labels":[]}'
check
expect "builder reached, other base: the paths rule, not the base rule" '[ "$rc" = 1 ] && ! blocked_comment | grep -q "must target"'
BASE=main

# Agent PRs are unchanged: an agent/issue branch with the issue's admin override passes.
new_case; BRANCH=agent/issue-5; repo infra/main.tf
fx "issue_view" '{"labels":[{"name":"allow:risk-2"}]}'
fx "repos/o/r/issues/5/events?per_page=100" '[{"event":"labeled","label":{"name":"allow:risk-2"},"actor":{"login":"admin1"}}]'
fx "repos/o/r/collaborators/admin1/permission" '{"role_name":"maintain"}'
check
expect "agent PR, issue override: passes, no log read" '[ "$rc" = 0 ]'
new_case; BRANCH=agent/issue-5; repo infra/main.tf; fx "issue_view" '{"labels":[]}'
check
expect "agent PR, no override: fails, blocks the issue" '[ "$rc" = 1 ] && grep -q "\"issue\", \"edit\", \"5\"" "$CALLS"'

# The builder pushed the head itself, on a person's branch: reached.
new_case; BRANCH=alice/fix; repo infra/main.tf; activity 'builder[bot]'; fx "issue_view" '{"labels":[]}'
check
expect "builder pushed the head: fails" '[ "$rc" = 1 ] && blocked_comment | grep -q "builder App pushed to this branch"'

# A branch name with characters a query string reads specially is encoded, not split.
new_case; BRANCH='alice/fix#2&x=1'; repo infra/main.tf; activity alice
check
expect "special branch name: the log for that branch is read" '[ "$rc" = 0 ] && [ ! -s "$CALLS" ]'
BRANCH=alice/fix

# A fork's PR is a person's: no log read, whatever it changes.
new_case; HEAD_REPO=someone/fork; repo infra/main.tf
check
expect "fork PR: passes without reading the log" '[ "$rc" = 0 ]'
HEAD_REPO=o/r

[ "$fail" = 0 ] && echo "protected-paths: all cases pass"
exit "$fail"
