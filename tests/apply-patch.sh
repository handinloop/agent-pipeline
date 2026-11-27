#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# apply-patch.yml: who may land a patch or merge the default branch, which diff is taken,
# what is refused, and the report. Offline: a stub gh and scratch git repositories.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/apply-patch.yml
export MODE PR=9 BRANCH=agent/issue-5 DEFAULT=main W SENDER SENDER_TYPE BASE=main STATE=open \
  CLIENT_ID=123 ENVIRONMENT=agent-push HAS_KEY=true GH_TOKEN=t
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null
labelled=2026-01-02T00:00:00Z

# A diff of a workflow whose context holds a bare ``` line (a script's heredoc).
patch='diff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml
--- a/.github/workflows/ci.yml
+++ b/.github/workflows/ci.yml
@@ -1,4 +1,4 @@
 name: ci
 # usage:
 ```
-on: push
+on: [push, pull_request]'
comment() { # author created updated body
  jq -n --arg u "$1" --arg c "$2" --arg e "$3" --arg b "$4" '{user: {login: $u}, created_at: $c, updated_at: $e, body: $b}'
}
good=$'<!-- agent:workflow-changes v1 -->\n**Workflow changes for a person to push.**\n\n````diff\n'"$patch"$'\n````\nRun: x'
check() { # mode sender type [comments-json]
  new_case; W="$T/apply-patch"; MODE=$1 SENDER=$2 SENDER_TYPE=$3
  fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
  fx "repos/o/r/collaborators/bob/permission" '{"role_name":"write"}'
  fx "repos/o/r/issues/9/labels" "[{\"name\":\"$MODE\"}]"
  fx "repos/o/r/issues/9/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"$MODE\"},\"created_at\":\"$labelled\"}]"
  fx "repos/o/r/issues/9/comments?per_page=100" "${4:-[]}"
  run_step "$wf" "Check who, where and what"
}
ok() { [ "$(grep '^ok=' "$T/output" | tail -n 1)" = ok=true ]; }   # the latest step's
reason() { cat "$W/reason" 2>/dev/null; }

c_good=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "$good")
check apply-patch alice User "[$c_good]"
expect "admin, good diff: ok" '[ "$rc" = 0 ] && ok'
expect "the patch is the fence's content, verbatim" 'diff "$W/patch.diff" <(printf "%s\n" "$patch")'
expect "sha256 recorded" '[ "$(wc -c < "$W/sha")" = 65 ]'

check apply-patch bob User "[$c_good]"
expect "write role: refused" '! ok && grep -q "role: write" <<< "$(reason)"'
check apply-patch 'acme-builder[bot]' Bot "[$c_good]"
expect "a bot: refused" '! ok && grep -q "not a person" <<< "$(reason)"'
BRANCH=feature/x check apply-patch alice User "[$c_good]"
expect "not an agent branch: refused" '! ok && grep -q "agent/issue-<n> branches only" <<< "$(reason)"'
HAS_KEY=false check merge-main alice User
expect "pusher App not set up: refused" '! ok && grep -q "pusher App isn.t set up" <<< "$(reason)"'
check apply-patch alice User "[$c_good]"; fx "repos/o/r/issues/9/labels" '[]'; run_step "$wf" "Check who, where and what"
expect "label gone: refused" 'grep -q "removed before this ran" <<< "$(reason)"'

late=$(comment 'github-actions[bot]' 2026-01-03T00:00:00Z 2026-01-03T00:00:00Z "${good/ci.yml/evil.yml}")
check apply-patch alice User "[$c_good, $late]"
expect "a comment after the label is ignored" 'ok && ! grep -q evil "$W/patch.diff"'
edited=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T05:00:00Z "$good")
forged=$(comment 'mallory' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "$good")
check apply-patch alice User "[$edited, $forged]"
expect "edited or forged comments are ignored" '! ok && grep -q "no workflow-changes comment" <<< "$(reason)"'
short=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "${good//\`\`\`\`/\`\`\`}")
check apply-patch alice User "[$short]"
expect "a three-backtick fence cut short by the diff: refused" '! ok && [ -n "$(reason)" ]'
outside=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "${good//.github\/workflows\/ci.yml/src/app.go}")
check apply-patch alice User "[$outside]"
expect "paths outside .github/workflows: refused" '! ok && grep -q "outside \`.github/workflows/\`" <<< "$(reason)"'
link=$'<!-- agent:workflow-changes v1 -->\n```diff\ndiff --git a/.github/workflows/l.yml b/.github/workflows/l.yml\nnew file mode 120000\n--- /dev/null\n+++ b/.github/workflows/l.yml\n@@ -0,0 +1 @@\n+/etc/passwd\n\\ No newline at end of file\n```'
check apply-patch alice User "[$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "$link")]"
expect "a symlink: refused" '! ok && grep -q symlink <<< "$(reason)"'
check merge-main alice User
expect "merge-main needs no comment" 'ok'

# The apply step, against scratch repositories.
repos() {
  git init -q -b main "$T/up"
  mkdir -p "$T/up/.github/workflows"; printf 'name: ci\n# usage:\n```\non: push\n' > "$T/up/.github/workflows/ci.yml"
  echo a > "$T/up/a.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm base
  git -C "$T/up" branch agent/issue-5
  git clone -q "$T/up" "$T/work/branch"; git -C "$T/work/branch" checkout -q agent/issue-5
}
check apply-patch alice User "[$c_good]"; repos
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: applied and staged" '[ "$rc" = 0 ] && ok && git -C "$T/work/branch" diff --cached --name-only | grep -qx .github/workflows/ci.yml'
check apply-patch alice User "[$c_good]"; repos
sed -i 's/on: push/on: workflow_dispatch/' "$T/work/branch/.github/workflows/ci.yml"; git -C "$T/work/branch" commit -qam moved
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: a patch that doesn't apply is refused" '! ok && grep -q "doesn.t apply" <<< "$(reason)"'

check merge-main alice User; repos
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: nothing to merge" '! ok && grep -q "nothing to merge" <<< "$(reason)"'
check merge-main alice User; repos
echo b > "$T/up/b.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm main2; git -C "$T/work/branch" fetch -q origin
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: staged, not committed" 'ok && [ -f "$T/work/branch/.git/MERGE_HEAD" ] && [ -f "$T/work/branch/b.txt" ]'
check merge-main alice User; repos
echo main > "$T/up/a.txt"; git -C "$T/up" commit -qam main2
echo branch > "$T/work/branch/a.txt"; git -C "$T/work/branch" commit -qam branch2; git -C "$T/work/branch" fetch -q origin
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: a conflict is named, never resolved" '! ok && grep -qF "conflicts in \`a.txt\`" <<< "$(reason)" && [ ! -f "$T/work/branch/.git/MERGE_HEAD" ]'

# The report: always a comment and the label removed; red only when nothing explains it.
report() { : > "$CALLS"; run_step "$wf" "Report"; }
check apply-patch bob User "[$c_good]"; report
expect "report: refusal is green, says why, removes the label" '[ "$rc" = 0 ] && grep -q "Not done:" "$CALLS" && grep -q "labels/apply-patch" "$CALLS"'
check apply-patch alice User "[$c_good]"; echo 0123456789abcdef > "$W/landed"; report
expect "report: landed" '[ "$rc" = 0 ] && grep -q "Applied" "$CALLS" && grep -q "0123456789ab" "$CALLS"'
check apply-patch alice User "[$c_good]"; report
expect "report: unexplained failure is red" '[ "$rc" = 1 ] && grep -q "run failed before it could finish" "$CALLS"'

[ "$fail" = 0 ] && echo "apply-patch: all cases pass"
exit "$fail"
