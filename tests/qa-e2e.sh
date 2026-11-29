#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# QA's E2E evidence is the run for the commit under review, waited for (bounded), and RUN.md
# says which run and commit the artifacts are from, or why there are none. QA starts right
# after the builder's push, when that commit's run has usually only just started; before
# this it took the branch's newest run, in progress or for an older commit, and a failed
# download went unsaid (handinloop/agent-pipeline#9).
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/qa.yml
step="E2E evidence for the reviewed commit"
export GH_TOKEN=ghs_runtoken1234567890 E2E=e2e.yml SHA=0123456789abcdef0123456789abcdef01234567
run_md() { cat "$T/in/e2e/RUN.md" 2>/dev/null; }

# A gh whose run list and run view answer from a per-call script: line k of $T/list (or
# $T/view) is the answer to the k-th call ("-" for an empty answer). run download makes a
# file and a symlink in --dir. Every call is logged to $T/gh.log.
scripted_gh() {
  rm -f "$T/bin/gh"
  cat > "$T/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$T/gh.log"
next() { local n; n=$(( $(cat "$T/$1.n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$T/$1.n"
  local a; a=$(sed -n "${n}p" "$T/$1"); [ -n "$a" ] || a=$(tail -n 1 "$T/$1"); [ "$a" = - ] || echo "$a"; }
case "$1 $2" in
  "run list") next list ;;
  "run view") next view ;;
  "run download") d=""; while [ $# -gt 0 ]; do [ "$1" = --dir ] && d=$2; shift; done
    echo '{"tests":"passed"}' > "$d/results.json"; ln -s /etc/passwd "$d/escape"; ;;
  *) exit 1 ;;
esac
SH
  chmod +x "$T/bin/gh"
  export T
}

new_case
fx run_list '[{"databaseId":41}]'
fx run_view '{"status":"completed","conclusion":"success"}'
fx run_download ''
WAIT_MINUTES=0 POLL_SECONDS=0 run_step "$wf" "$step"
expect "completed run for the commit: RUN.md names the run, the commit and its conclusion" \
  '[ "$rc" = 0 ] && run_md | grep -q "Run 41, for this commit, finished with conclusion \`success\`" && run_md | grep -q "$SHA"'

new_case
WAIT_MINUTES=0 POLL_SECONDS=0 run_step "$wf" "$step"
expect "no run for the commit within the wait: RUN.md says there is no evidence, and green" \
  '[ "$rc" = 0 ] && run_md | grep -q "No evidence:\*\* no run of this workflow for this commit was found within 0 minutes"'

new_case
fx run_list '[{"databaseId":41}]'
fx run_view '{"status":"in_progress","conclusion":null}'
WAIT_MINUTES=0 POLL_SECONDS=0 run_step "$wf" "$step"
expect "run still in progress at the deadline: no evidence, named as such, nothing downloaded" \
  '[ "$rc" = 0 ] && run_md | grep -q "run 41 for this commit was still \`in_progress\` after 0 minutes" && [ "$(ls "$T/in/e2e")" = RUN.md ]'

new_case
fx run_list '[{"databaseId":41}]'
fx run_view '{"status":"completed","conclusion":"failure"}'
WAIT_MINUTES=0 POLL_SECONDS=0 run_step "$wf" "$step"
expect "finished, but the download fails: RUN.md says so with the conclusion" \
  '[ "$rc" = 0 ] && run_md | grep -q "run 41 for this commit finished (\`failure\`), but its artifacts couldn.t be downloaded"'

# Waiting: the run isn't listed yet, then is in progress, then completes.
new_case; scripted_gh
printf -- '-\n42\n' > "$T/list"
printf 'in_progress \ncompleted success\n' > "$T/view"
WAIT_MINUTES=1 POLL_SECONDS=0 run_step "$wf" "$step"
expect "waits: not listed, then in progress, then completed: evidence from that run" \
  '[ "$rc" = 0 ] && run_md | grep -q "Run 42, for this commit, finished with conclusion \`success\`" && [ -f "$T/in/e2e/results.json" ]'
expect "waits: looked the run up by the commit under review, never the branch's newest" \
  'grep -q -- "run list .*--commit $SHA" "$T/gh.log" && ! grep -q -- "--branch" "$T/gh.log" && [ "$(grep -c "^run list" "$T/gh.log")" = 2 ] && [ "$(grep -c "^run view" "$T/gh.log")" = 2 ]'
expect "waits: a symlink in the artifacts is removed" '[ ! -e "$T/in/e2e/escape" ] && [ ! -L "$T/in/e2e/escape" ]'

new_case
SHA="" WAIT_MINUTES=0 POLL_SECONDS=0 run_step "$wf" "$step"
expect "no commit to look up: the step fails" '[ "$rc" != 0 ]'

# The wiring: the step only runs with an E2E workflow, after the PR step, and the prompt
# sends QA to RUN.md first.
qa=$(cat "$root/$wf")
expect "the step runs only when e2e-workflow is set, and takes the PR step's commit" \
  'python3 -c "import sys,yaml; s=[x for x in yaml.safe_load(open(sys.argv[1]))[\"jobs\"][\"review\"][\"steps\"] if x.get(\"name\")==sys.argv[2]][0]; assert \"inputs.e2e-workflow != \" in s[\"if\"]; assert s[\"env\"][\"SHA\"]==\"\${{ steps.pr.outputs.sha }}\"; assert s[\"env\"][\"WAIT_MINUTES\"]==\"\${{ inputs.e2e-wait-minutes }}\"" "$root/$wf" "$step"'
expect "the prompt sends QA to RUN.md first" 'grep -q "read its RUN.md first" <<< "$qa"'
expect "the PR step no longer takes the branch's newest run" '! grep -q -- "--branch \"\$BRANCH\" --workflow" <<< "$qa"'

[ "$fail" = 0 ] && echo "qa-e2e: ok"
exit "$fail"
