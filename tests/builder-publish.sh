#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# builder.yml's publish step: the workflow-changes comment's fence, and why a run stopped.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/builder.yml
step="Hand on to QA, or stop"
export N=5 RESULT HEAD_BEFORE=aaa EVENT=issues GH_TOKEN=t ROUTER_TOKEN=rt DEFAULT=main MAIN="" START="" MERGEABLE_POLL_SECONDS=0
publish() { # $1 result; leaves .agent-out files from the caller in $T/out
  RESULT=$1
  fx "pr_list" '[{"number":9,"isCrossRepository":false}]'
  fx "repos/o/r/actions/runs/7/attempts/1/jobs?per_page=100" \
    '{"jobs":[{"id":101,"name":"builder / route"},{"id":102,"name":"builder / build"}]}'
  run_step "$wf" "$step"
}
comment_on() { jq -r --arg n "$1" 'select(.args[0:3] == ["pr","comment",$n] or .args[0:3] == ["issue","comment",$n])
  | (if .stdin != "" then .stdin else (.args | index("--body-file")) as $i | .args[$i+1] end)' "$CALLS"; }

# A diff of a Markdown file whose context holds a bare ``` line, and one of ```` (four).
new_case; mkdir -p "$T/out"
cat > "$T/out/workflow-changes.diff" <<'DIFF'
diff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml
--- a/.github/workflows/ci.yml
+++ b/.github/workflows/ci.yml
@@ -1,3 +1,3 @@
 # Example:
 ````
-name: ci
+name: ci2
DIFF
publish success
body=$(cat "$T/changes.md")
expect "changes: posted on the PR by the publish job" 'grep -q "\"pr\", \"comment\", \"9\"" "$CALLS"'
expect "changes: marker first" '[ "$(head -1 <<< "$body")" = "<!-- agent:workflow-changes v1 -->" ]'
expect "changes: fence longer than any backtick run in the diff" 'grep -qx "\`\`\`\`\`diff" <<< "$body" && grep -qx "\`\`\`\`\`" <<< "$body"'
expect "changes: the diff verbatim inside the fence" \
  'diff <(awk "/^\`\`\`\`\`diff\$/{f=1;next} /^\`\`\`\`\`\$/{f=0} f" <<< "$body") "$T/out/workflow-changes.diff"'
expect "changes: stops, pointing at the comment" 'grep -q "workflow-changes comment on #9" "$CALLS" && grep -q "needs-human:blocked" "$CALLS"'

# A short diff still gets a three-backtick fence.
new_case; mkdir -p "$T/out"; printf 'diff --git a/x b/x\n+y\n' > "$T/out/workflow-changes.diff"
publish success
expect "changes: at least three backticks" 'grep -qx "\`\`\`diff" "$T/changes.md"'

# With no PR, the comment goes on the issue and says apply-patch can't land it.
new_case; mkdir -p "$T/out"; printf 'diff --git a/x b/x\n+y\n' > "$T/out/workflow-changes.diff"
RESULT=success; fx "pr_list" '[]'; run_step "$wf" "$step"
expect "no PR: on the issue, by hand" 'grep -q "\"issue\", \"comment\", \"5\"" "$CALLS" && grep -q "apply-patch. can.t land it" "$T/changes.md"'
# A diff too long for a comment points at the artifact, and the run still stops cleanly.
new_case; mkdir -p "$T/out"; { echo 'diff --git a/x b/x'; for i in $(seq 4000); do echo "+line $i padding padding padding"; done; } > "$T/out/workflow-changes.diff"
publish success
expect "huge diff: artifact pointer, still blocked" '[ "$rc" = 0 ] && grep -q "too long for a comment" "$T/changes.md" && grep -q needs-human:blocked "$CALLS"'

# A lost runner and a timeout are named, from the agent job's annotations.
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The self-hosted runner: agent-7 lost communication with the server. Verify the machine is running."}]'
publish failure
expect "lost runner: named, no log to read" 'grep -q "lost its runner part way" "$CALLS" && grep -q "agent-7 lost communication" "$CALLS" && ! grep -q "Read the run.s log" "$CALLS"'
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The job running on runner x has exceeded the maximum execution time of 60 minutes."}]'
publish cancelled
expect "timeout: named" 'grep -q "hit its time limit" "$CALLS"'
# A cancel can carry "received a shutdown signal" too: not a lost runner.
new_case
fx "repos/o/r/check-runs/102/annotations" '[{"message":"The runner has received a shutdown signal."}]'
publish cancelled
expect "cancel with a shutdown signal: generic" 'grep -q "ended: cancelled" "$CALLS" && ! grep -q "lost its runner" "$CALLS"'
# Annotations that can't be read: the generic text, and the run still stops.
new_case
publish failure
expect "unreadable annotations: generic, still blocked" '[ "$rc" = 0 ] && grep -q "ended: failure. Read the run.s log" "$CALLS" && grep -q needs-human:blocked "$CALLS"'

# A timeout says whether the run pushed: the branch's head now against the route's.
OLD=1111111111111111111111111111111111111111 NEW=2222222222222222222222222222222222222222
timeout_ann() { fx "repos/o/r/check-runs/102/annotations" '[{"message":"The job has exceeded the maximum execution time of 1h0m0s"}]'; }
new_case; timeout_ann; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"
HEAD_BEFORE=$OLD publish cancelled
expect "timeout that pushed: says so, no log to read" 'grep -q "It pushed agent/issue-5 (11111111 to 22222222) before the limit" "$CALLS" && grep -q "no fault in its log" "$CALLS" && grep -q needs-human:blocked "$CALLS"'
new_case; timeout_ann; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$OLD\"}}"
HEAD_BEFORE=$OLD publish failure
expect "timeout that pushed nothing: says so" 'grep -q "It pushed nothing to agent/issue-5 before the limit" "$CALLS"'
new_case; timeout_ann
HEAD_BEFORE=$OLD publish cancelled
expect "timeout, branch unreadable: the generic line, still blocked" 'grep -q "Its work up to its last push, if any, is on agent/issue-5" "$CALLS" && grep -q needs-human:blocked "$CALLS"'

# Handing on to QA: not onto a PR that conflicts with the default branch (QA wouldn't start).
handover() { # $1 the PR's mergeable field
  fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"
  fx "repos/o/r/pulls/9" "{\"mergeable\":$1}"
  HEAD_BEFORE=$OLD publish success; }
new_case; handover true
expect "mergeable: handed on to QA" 'grep -qF "\"agent:qa\"" "$CALLS" && ! grep -q needs-human:blocked "$CALLS"'
new_case; handover false
expect "conflicting: stopped, pointing at resolve-conflict and the trigger it needs, not handed on" 'grep -q "conflicts with .main., so QA wouldn.t start" "$CALLS" && grep -q "add .resolve-conflict." "$CALLS" && grep -q "pull_request_target. trigger" "$CALLS" \
  && grep -q needs-human:blocked "$CALLS" && ! grep -qF "\"agent:qa\"" "$CALLS"'
new_case; handover null
expect "mergeability unknown: handed on, with a warning" 'grep -qF "\"agent:qa\"" "$CALLS" && grep -q "hadn.t worked out" "$T/stdout"'

# A merge round (resolve-conflict): done only if the branch now holds main's commit; never moves labels.
MAINSHA=3333333333333333333333333333333333333333
merge_publish() { # $1 result; $2 the compare's status
  fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"
  [ -z "${2:-}" ] || fx "repos/o/r/compare/$MAINSHA...$NEW" "{\"status\":\"$2\"}"
  EVENT=pull_request_target MAIN=$MAINSHA HEAD_BEFORE=$OLD publish "$1"; }
no_labels() { ! jq -e 'select(.args[1] == "edit")' "$CALLS" > /dev/null; }
no_adds() { ! grep -qF -- '"--add-label"' "$CALLS"; }
new_case; fx pr_view '{"labels":[]}'; fx issue_view '{"labels":[]}'; merge_publish success ahead
expect "merge round: merged, said on the PR, no label moved" 'comment_on 9 | grep -q "Merged\*\* .main. (at .333333333333.) into agent/issue-5, now at .222222222222." \
  && comment_on 9 | grep -q "an admin or maintainer adds .agent:qa." && no_labels'
new_case; fx pr_view '{"labels":[{"name":"needs-human:blocked"},{"name":"agent:qa"}]}'; fx issue_view '{"labels":[{"name":"needs-human:blocked"}]}'
merge_publish success ahead
expect "merge round: names needs-human:blocked on the PR and the issue and the leftover agent:qa, moves none" \
  'comment_on 9 | grep -q "removes .needs-human:blocked. from this pull request and issue #5, removes .agent:qa., then adds .agent:qa." && no_labels'
new_case; fx pr_view '{"labels":[]}'; fx issue_view '{"labels":[{"name":"needs-human:blocked"}]}'; merge_publish success ahead
expect "merge round: blocked on the issue only, named" 'comment_on 9 | grep -q "removes .needs-human:blocked. from issue #5, then adds"'
new_case; fx pr_view '{"labels":[{"name":"agent:revise"}]}'; fx issue_view '{"labels":[]}'; merge_publish success ahead
expect "merge round: QA's earlier request for changes is said, with a running revise round to finish first, agent:revise stays" \
  'comment_on 9 | grep -q "agent:revise. is from QA.s review of an earlier commit. If a revise round is running, let it finish first" && comment_on 9 | grep -q "removes .agent:revise., then adds .agent:qa." && no_labels'
# A label read that fails is said, and the comment names every label to check, not only agent:qa.
new_case; fx issue_view '{"labels":[]}'; merge_publish success ahead
expect "merge round: the PR's labels unreadable: said, every label named, a warning" \
  'comment_on 9 | grep -q "couldn.t read the labels on this pull request, so" && comment_on 9 | grep -q "removes .needs-human:blocked. from this pull request and issue #5, and .agent:qa., .agent:revise. and .needs-human:review. from this pull request, where they are on, then adds .agent:qa." \
  && grep -q "::warning::couldn.t read the labels on this pull request" "$T/stdout" && no_labels'
new_case; fx pr_view '{"labels":[]}'; merge_publish success ahead
expect "merge round: the issue's labels unreadable: said too" 'comment_on 9 | grep -q "couldn.t read the labels on issue #5, so" && comment_on 9 | grep -q "removes .needs-human:blocked. from this pull request and issue #5"'
new_case; fx pr_view '{"labels":[{"name":"needs-human:review"}]}'; fx issue_view '{"labels":[]}'; merge_publish success ahead
expect "merge round: a needs-human:review from before the merge is called stale, and stays" \
  'comment_on 9 | grep -q "needs-human:review. is from QA.s review of the commit before this merge" && comment_on 9 | grep -q "removes .needs-human:review., then adds" && no_labels'
# The PR closed while the round waited: said on the issue, not a red run.
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"; fx "repos/o/r/compare/$MAINSHA...$NEW" '{"status":"ahead"}'
RESULT=success; fx "pr_list" '[]'; EVENT=pull_request_target MAIN=$MAINSHA HEAD_BEFORE=$OLD START=$NEW run_step "$wf" "$step"
expect "merge round: no open PR any more, said on the issue, green" '[ "$rc" = 0 ] && comment_on 5 | grep -q "no open pull request for agent/issue-5" && ! grep -q "Nothing to merge" "$CALLS"'
# A round queued behind one that already merged: nothing to do, said as such, not a quiet-run stop.
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"; fx "repos/o/r/compare/$MAINSHA...$NEW" '{"status":"ahead"}'
EVENT=pull_request_target MAIN=$MAINSHA HEAD_BEFORE=$OLD START=$NEW publish success
expect "merge round: already merged by an earlier round, nothing to merge" 'comment_on 9 | grep -q "Nothing to merge:\*\* agent/issue-5 already had .main." && ! grep -q "Merge round stopped" "$CALLS" && no_labels'
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"; fx "repos/o/r/compare/$MAINSHA...$NEW" '{"status":"diverged"}'
EVENT=pull_request_target MAIN=$MAINSHA HEAD_BEFORE=$OLD START=$NEW publish success
expect "merge round: pushed nothing, main not in: a quiet run" 'comment_on 9 | grep -q "Merge round stopped:\*\* quiet run" && no_labels'
# A revise round whose branch moved before the build started and that pushed nothing: quiet, not handed on.
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"
EVENT=pull_request HEAD_BEFORE=$OLD START=$NEW publish success
expect "pushed nothing since the build started: a quiet run" 'grep -q "quiet run" "$CALLS" && ! grep -qF "\"agent:qa\"" "$CALLS"'
# A build round that pushed nothing and has no PR is a quiet run, as before merge rounds.
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$OLD\"}}"
RESULT=success; fx "pr_list" '[]'; HEAD_BEFORE=$OLD run_step "$wf" "$step"
expect "build round, pushed nothing, no PR: still a quiet run" 'comment_on 5 | grep -q "Stopped:\*\* quiet run" && ! grep -q "no open pull request" "$CALLS"'
new_case; fx "repos/o/r/branches/agent/issue-5" "{\"commit\":{\"sha\":\"$NEW\"}}"
RESULT=success; fx "pr_list" '[]'; HEAD_BEFORE=$OLD run_step "$wf" "$step"
expect "build round, pushed, no PR: no open pull request" 'comment_on 5 | grep -q "Stopped:\*\* no open pull request for agent/issue-5"'
# A workflow change in a merge round: landed, then resolve-conflict again, not agent:build.
new_case; mkdir -p "$T/out"; printf 'diff --git a/x b/x\n+y\n' > "$T/out/workflow-changes.diff"; merge_publish success ahead
expect "merge round: workflow changes say to add resolve-conflict again" 'grep -q "then adds .resolve-conflict. to this pull request again" "$T/changes.md" && ! grep -q "re-adds .agent:build." "$T/changes.md"'
new_case; merge_publish success diverged
expect "merge round: pushed without main, stopped on the PR" 'comment_on 9 | grep -q "Merge round stopped:.*doesn.t contain .main." && no_labels && ! comment_on 5 | grep -q .'
new_case; timeout_ann; merge_publish cancelled
expect "merge round: a timeout says to add the label again" 'comment_on 9 | grep -q "add .resolve-conflict. to the pull request again" && no_labels'
new_case; mkdir -p "$T/out"; echo "The conflict in a.txt changes what AC-2 asks." > "$T/out/escalation.md"; merge_publish success ahead
expect "merge round: an escalation stops it on the PR" 'comment_on 9 | grep -q "Merge round stopped:\*\* the builder has a question" && comment_on 9 | grep -q "AC-2" && no_labels'

# A route that fails is said on the issue or PR, once, instead of a silent red run.
rstep="Say the route failed"
new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
EVENT=issues RESULT=failure TELL=5 RUN_URL=https://github.example/o/r/actions/runs/7 run_step "$wf" "$rstep"
expect "route failed: said on the issue, with how to retry" 'jq -r "select(.args[3] == \"repos/o/r/issues/5/comments\") | .stdin" "$CALLS" | grep -q "^<!-- agent:route-failed v1 --> \*\*Not started:\*\* the builder.s route job failed.*re-running the failed jobs"'
new_case; fx "repos/o/r/issues/9/comments?per_page=100" '[{"user":{"login":"github-actions[bot]"},"created_at":"t","updated_at":"t","body":"<!-- agent:route-failed v1 --> **Not started:** ..."}]'
EVENT=pull_request_target RESULT=failure TELL=9 RUN_URL=x run_step "$wf" "$rstep"
expect "route failed: not said twice in a row" '[ ! -s "$CALLS" ]'
new_case; fx "repos/o/r/issues/9/comments?per_page=100" '[]'
EVENT=pull_request_target RESULT=failure TELL=9 RUN_URL=x run_step "$wf" "$rstep"
expect "route failed on a merge round: add the label again" 'grep -q "add .resolve-conflict. to the pull request again" "$CALLS"'
# A cancelled route: said only when GitHub's annotation says it hit its time limit.
rjobs() { fx "repos/o/r/actions/runs/7/attempts/1/jobs?per_page=100" '{"jobs":[{"id":201,"name":"builder / route"}]}'; }
new_case; rjobs; fx "repos/o/r/check-runs/201/annotations" '[{"message":"The job has exceeded the maximum execution time of 5m0s"}]'; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
EVENT=issues RESULT=cancelled TELL=5 RUN_URL=x run_step "$wf" "$rstep"
expect "route timed out: said, as failed or hit its time limit" 'grep -q "failed or hit its time limit" "$CALLS"'
new_case; rjobs; fx "repos/o/r/check-runs/201/annotations" '[]'
EVENT=issues RESULT=cancelled TELL=5 RUN_URL=x run_step "$wf" "$rstep"
expect "route cancelled by a person: nothing said, green" '[ "$rc" = 0 ] && [ ! -s "$CALLS" ]'
new_case; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
EVENT=issues RESULT=cancelled TELL=5 RUN_URL=x run_step "$wf" "$rstep"
expect "route cancelled, GitHub unreadable: said anyway, with a warning" 'grep -q "failed or hit its time limit" "$CALLS" && grep -q "couldn.t read why the route was cancelled" "$T/stdout"'
# One annotation read found the time limit and a later one failed: the hit stands, no warning.
new_case; fx "repos/o/r/actions/runs/7/attempts/1/jobs?per_page=100" '{"jobs":[{"id":201,"name":"builder / route"},{"id":202,"name":"x / route"}]}'
fx "repos/o/r/check-runs/201/annotations" '[{"message":"The job has exceeded the maximum execution time of 5m0s"}]'; fx "repos/o/r/issues/5/comments?per_page=100" '[]'
EVENT=issues RESULT=cancelled TELL=5 RUN_URL=x run_step "$wf" "$rstep"
expect "route timed out, a later read failed: said, no warning" 'grep -q "failed or hit its time limit" "$CALLS" && ! grep -q "couldn.t read why" "$T/stdout"'

# Re-running only a failed job keeps the jobs before it from the earlier attempt, and their
# artifacts carry that attempt's number: each download names the attempt of the job that uploaded.
python3 - "$root" <<'PY2' || fail=1
import pathlib, sys, yaml
for name in ("builder.yml", "builder-wif.yml"):
    jobs = yaml.safe_load((pathlib.Path(sys.argv[1]) / ".github/workflows" / name).read_text())["jobs"]
    want = {"build": "agent-in-builder-${{ github.run_id }}-${{ needs.route.outputs.attempt || github.run_attempt }}",
            "publish": "agent-out-builder-${{ github.run_id }}-${{ needs.build.outputs.attempt || github.run_attempt }}"}
    for job, up in (("route", "build"), ("build", "publish")):
        if jobs[job]["outputs"].get("attempt") != "${{ github.run_attempt }}":
            print(f"FAIL: {name}: {job} doesn't output its attempt"); sys.exit(1)
        got = [s["with"]["name"] for s in jobs[up]["steps"] if "download-artifact" in str(s.get("uses", ""))]
        if got != [want[up]]:
            print(f"FAIL: {name}: {up} downloads {got}, not {want[up]}"); sys.exit(1)
PY2

[ "$fail" = 0 ] && echo "builder publish: all cases pass"
exit "$fail"
