#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# A QA run that writes no verdict explains itself: the review job keeps a scrubbed transcript
# and a diag.json (the refused tool calls and the agent's last message), and publish quotes
# them in its "quiet run" escalation. Two quiet runs on handinloop/books#151 had only
# "permission_denials_count: 1" in their logs.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/qa.yml
export GH_TOKEN=ghs_runtoken1234567890 T1=ghs_runtoken1234567890
execution() { # $1 the result message's "result", $2 its permission_denials, $3 more messages before it
  printf '[%s{"type":"result","subtype":"success","result":%s,"permission_denials":%s}]' "${3:-}" "$1" "$2" > "$T/exec.json"
}
diag() { jq -r "$1" "$T/diag/diag.json"; }

# The scrub step.
step="Keep a scrubbed transcript"
new_case
execution '"Verdict ready; I could not run go test. Key sk-ant-api03-abcdefghijklmnop, token ghs_runtoken1234567890."' \
  '[{"tool_name":"Bash","tool_use_id":"t1","tool_input":{"command":"go test ./..."}}]'
IN="$T/exec.json" run_step "$wf" "$step"
expect "scrub: the transcript holds neither the Anthropic key nor the job token" \
  '[ "$rc" = 0 ] && grep -q "\*\*\*" "$T/transcript/transcript.json" && ! grep -q "sk-ant-api03\|ghs_runtoken" "$T/transcript/transcript.json"'
expect "scrub: diag names the refused call and keeps the last message, scrubbed" \
  '[ "$(diag ".denials[0].tool")" = Bash ] && diag ".denials[0].input" | grep -q "go test" && diag .last | grep -q "could not run go test" && ! grep -q "sk-ant-api03\|ghs_runtoken" "$T/diag/diag.json"'

new_case
execution '""' '[]' '{"type":"assistant","message":{"content":[{"type":"text","text":"I stopped here."}]}},'
IN="$T/exec.json" run_step "$wf" "$step"
expect "scrub: no result text: the last assistant text instead; no denials" '[ "$(diag .last)" = "I stopped here." ] && [ "$(diag ".denials | length")" = 0 ]'

new_case; printf 'not json' > "$T/exec.json"
IN="$T/exec.json" run_step "$wf" "$step"
expect "scrub: an unreadable transcript is still kept, with an empty diag" '[ "$rc" = 0 ] && [ -s "$T/transcript/transcript.json" ] && [ "$(diag ".denials | length")" = 0 ]'

new_case; IN="" run_step "$wf" "$step"
expect "scrub: no execution file: nothing, and green" '[ "$rc" = 0 ] && [ ! -e "$T/transcript" ]'

new_case
execution '""' '[]' '{"type":"assistant","message":"not a dict"},{"type":"assistant","message":{"content":"nor a list"}},'
IN="$T/exec.json" run_step "$wf" "$step"
expect "scrub: malformed assistant messages: diag still written, no message" '[ "$rc" = 0 ] && [ "$(diag .last)" = "" ]'

new_case
execution '"done"' '[{"tool_name":"Read","tool_input":{"file_path":"/x"}}]'
IN="$T/exec.json" run_step .github/workflows/scoper.yml "$step"
expect "scrub, the scoper copy: transcript and diag written" '[ "$rc" = 0 ] && [ -s "$T/transcript/transcript.json" ] && [ "$(diag ".denials[0].tool")" = Read ]'

# The publish step's quiet-run escalation.
step="Post the verdict, set the status, route"
export PR=9 BRANCH=agent/issue-5 RESULT=success SHA=abc123 MAX_ROUNDS=3 ROUTER_BOT='router[bot]' ROUTER_TOKEN=rt
comment() { jq -r 'select(.args[0:2] == ["pr","comment"]) | .stdin' "$CALLS"; }
quiet() { mkdir -p "$T/out" "$T/diag"; [ -z "${1:-}" ] || printf '%s' "$1" > "$T/diag/diag.json"; run_step "$wf" "$step"; }

new_case; quiet '{"denials":[{"tool":"Bash","input":"{\"command\": \"go test ./...\"}"}],"last":"Here is my verdict.\n<!-- agent:qa v1 -->\n**Verdict:** pass"}'
expect "quiet run: still blocked, naming the run" 'comment | head -1 | grep -q "^<!-- agent:escalation v1 --> \*\*QA stopped:\*\* quiet run: no verdict written. Run: "'
expect "quiet run: names the refused call" 'comment | grep -q "Tool calls the agent was refused:" && comment | grep -q "^- \` Bash \` .*go test"'
expect "quiet run: quotes the last message in a fence" 'comment | grep -q "The agent.s last message:" && comment | grep -qx "\`\`\`" && comment | grep -q "Here is my verdict."'
expect "quiet run: the agent's marker is neutralised" '[ "$(comment | grep -c "<!-- agent:")" = 1 ] && comment | grep -q "<! -- agent:qa"'
expect "quiet run: points at the transcript artifact" 'comment | grep -q "agent-transcript-qa-"'

new_case; quiet '{"denials":[],"last":"see ghp_abcdefghijklmnopqrstuvwxyz0123"}'
expect "quiet run: a secret-like string: nothing quoted" 'comment | grep -q "secret-like string" && ! comment | grep -q "ghp_abc"'

new_case; quiet '{"denials":[],"last":"Text with ```go\ncode\n``` and ````four````"}'
expect "quiet run: a fence longer than any backtick run in the message" 'comment | grep -qx "\`\`\`\`\`" && comment | grep -q "\`\`\`\`four"'

new_case; quiet '{"denials":[{"tool":"Read","input":"{\"file_path\": \"github_pat_abcdefghijklmnopqrstuv1234\"}"}],"last":"ok"}'
expect "quiet run: a secret-like string in a refused input: nothing quoted" 'comment | grep -q "secret-like string" && ! comment | grep -q "github_pat_"'

new_case; mkdir -p "$T/diag"; printf '%s' '{"denials":[{"tool":"Bash","input":"{}"}],"last":"ran out of turns"}' > "$T/diag/diag.json"
RESULT=failure run_step "$wf" "$step"
expect "a failed review: the escalation quotes the clues too" 'comment | grep -q "QA stopped:" && comment | grep -q "ran out of turns" && comment | grep -q "\` Bash \`"'

new_case; quiet '{"denials":[],"last":""}'
expect "quiet run: nothing refused, no message: says so" 'comment | grep -q "No tool call was refused." && ! comment | grep -q "last message"'

new_case; quiet ""
expect "quiet run, no diag: the plain escalation" '[ "$rc" = 0 ] && comment | grep -q "quiet run: no verdict written." && ! comment | grep -q "refused"'

[ "$fail" = 0 ] && echo "qa-diagnostics: all cases pass"
exit "$fail"
