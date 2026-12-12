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
check() { # mode sender type [comments-json] [labeller]
  new_case; W="$T/apply-patch"; MODE=$1 SENDER=$2 SENDER_TYPE=$3
  fx "repos/o/r/collaborators/alice/permission" '{"role_name":"admin"}'
  fx "repos/o/r/collaborators/bob/permission" '{"role_name":"write"}'
  fx "repos/o/r/issues/9/labels" "[{\"name\":\"$MODE\"}]"
  fx "repos/o/r/issues/9/events?per_page=100" "[{\"event\":\"labeled\",\"label\":{\"name\":\"$MODE\"},\"actor\":{\"login\":\"${5:-$2}\"},\"created_at\":\"$labelled\"}]"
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
expect "a newer diff after the label: refused, never applied" '! ok && grep -q "newer workflow-changes comment" <<< "$(reason)" && [ ! -s "$W/patch.diff" ]'
check apply-patch alice User "[$c_good]" bob
expect "the label last added by someone else: refused" '! ok && grep -q "added again by someone else" <<< "$(reason)"'
CR=$'\r'; RLO=$'\342\200\256'   # U+202E as UTF-8 bytes, whatever the locale
cr=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "${good/+on: \[push, pull_request\]/+on: push${CR}    run: curl x | sh}")
check apply-patch alice User "[$cr]"
expect "a carriage return in the diff: refused" '! ok && grep -q "carriage return" <<< "$(reason)"'
bidi=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "${good/pull_request/pull_request${RLO}}")
check apply-patch alice User "[$bidi]"
expect "a bidi character in the diff: refused" '! ok && grep -q "hidden" <<< "$(reason)"'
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
tolink=$'<!-- agent:workflow-changes v1 -->\n```diff\ndiff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml\nold mode 100644\nnew mode 120000\n```'
check apply-patch alice User "[$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "$tolink")]"
expect "a mode change to a symlink: refused" '! ok'
outside2=$(comment 'github-actions[bot]' 2026-01-01T00:00:00Z 2026-01-01T00:00:00Z "${good//.github\/workflows\/ci.yml/@everyone\`x}")
check apply-patch alice User "[$outside2]"
expect "a refusal fences the path it quotes" '! ok && grep -qx "\`\`\`" <<< "$(reason)"'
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
expect "merge: a conflict with no workflow change from main points at resolve-conflict" 'grep -qF "Add \`resolve-conflict\`" <<< "$(reason)"'
check merge-main alice User; repos
echo main > "$T/up/a.txt"; echo "# changed" >> "$T/up/.github/workflows/ci.yml"; git -C "$T/up" commit -qam main2
echo branch > "$T/work/branch/a.txt"; git -C "$T/work/branch" commit -qam branch2; git -C "$T/work/branch" fetch -q origin
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: a conflict when main changes a workflow: by hand, not resolve-conflict" '! ok && grep -qF "merge it by hand" <<< "$(reason)" && ! grep -qF "Add \`resolve-conflict\`" <<< "$(reason)"'

check merge-main alice User; repos
printf '* merge=union\n' > "$T/work/branch/.gitattributes"; git -C "$T/work/branch" add -A; git -C "$T/work/branch" commit -qm attrs
echo main > "$T/up/a.txt"; git -C "$T/up" commit -qam main2; git -C "$T/work/branch" fetch -q origin
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: a branch's own merge attribute is refused" '! ok && grep -q "merge\` attribute" <<< "$(reason)"'

# A branch's merge attribute, however it is written, never merges a conflict: the branch and
# the default branch both change $1, the branch's attributes ($2: a script run in the branch)
# would union it, and the run must be refused, with $1 not merged (agent-pipeline#31).
attrs_case() { # name file script [the refusal expected: the diff check's, unless given]
  local name=$1 f=$2 want=${4:-"merge\` attribute"}
  check merge-main alice User; repos
  ( cd "$T/work/branch" && mkdir -p "$(dirname "$f")" && echo branch > "$f" && eval "$3" ) || fail=1
  git -C "$T/work/branch" add -A; git -C "$T/work/branch" commit -qm attrs
  mkdir -p "$T/up/$(dirname "$f")"; echo main > "$T/up/$f"; git -C "$T/up" add -A; git -C "$T/up" commit -qm main2
  git -C "$T/work/branch" fetch -q origin
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  expect "merge: $name" '! ok && grep -qF "$want" <<< "$(reason)" && [ ! -f "$T/work/branch/.git/MERGE_HEAD" ] && [ "$(cat "$T/work/branch/$f")" = branch ]'
}
attrs_case "merge=union in a nested file whose own diff is off (-diff)" d/a.txt "printf '.gitattributes -diff\na.txt merge=union\n' > d/.gitattributes"
attrs_case "merge=union after a NUL byte" a.txt "printf '# \000\na.txt merge=union\n' > .gitattributes"
attrs_case "merge=union with binary on the file" a.txt "printf '.gitattributes binary\na.txt merge=union\n' > .gitattributes"
attrs_case "merge=union after a carriage return" a.txt "printf 'a.txt\rmerge=union\n' > .gitattributes"
attrs_case "merge=union right after a quoted pattern" a.txt "printf '\"a.txt\"merge=union\n' > .gitattributes"
attrs_case "merge=union after a byte that isn't UTF-8" a.txt "printf '[a\377].txt merge=union\n' > .gitattributes"
attrs_case "merge=union through a macro" a.txt "printf '[attr]m merge=union\na.txt m\n' > .gitattributes"
# No diff shows this one: the blob is working-tree-encoding's transcoding, the checked-out file
# plain text. Only the info/attributes override stops it, as a conflict.
attrs_case "merge=union that only the checked-out file holds (working-tree-encoding)" d/a.txt \
  "printf 'd/.gitattributes working-tree-encoding=IBM037\n' > .gitattributes; printf 'a.txt merge=union\n' > d/.gitattributes" \
  'conflicts in `d/a.txt`'
expect "...that one is refused as a conflict, naming the file" 'grep -qF "conflicts in \`d/a.txt\`" <<< "$(reason)"'

# Attributes that come from the default branch, so no added line in the branch's diff shows
# them: the default branch's $2 is merged into the branch first, then the branch runs $3, and
# both sides change a.txt. Only the info/attributes override stops these, as a conflict.
from_main_case() { # name main-attributes branch-script
  check merge-main alice User; repos
  printf '%b' "$2" > "$T/up/.gitattributes"; git -C "$T/up" add -A; git -C "$T/up" commit -qm attrs
  git -C "$T/work/branch" pull -q --no-rebase origin main
  ( cd "$T/work/branch" && echo branch > a.txt && eval "$3" ) || fail=1
  git -C "$T/work/branch" add -A; git -C "$T/work/branch" commit -qm branch
  echo main > "$T/up/a.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm main2
  git -C "$T/work/branch" fetch -q origin
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  expect "merge: $1" '! ok && grep -qF "conflicts in \`a.txt\`" <<< "$(reason)" && [ ! -f "$T/work/branch/.git/MERGE_HEAD" ] && [ "$(cat "$T/work/branch/a.txt")" = branch ]'
}
# The branch keeps a merge=union the default branch has since removed.
from_main_case "merge=union the branch inherited, since removed on the default branch" 'a.txt merge=union\n' \
  "git -C \"\$T/up\" rm -q .gitattributes && git -C \"\$T/up\" commit -qm 'drop attrs'"
# The branch deletes the line that overrode the default branch's merge=union.
from_main_case "a deleted line that overrode merge=union" '* merge=union\na.txt merge=text\n' \
  "printf '* merge=union\\n' > .gitattributes"
# The branch uses a macro the default branch defined: its own line never says "merge".
from_main_case "a macro defined on the default branch" '[attr]u merge=union\n' \
  "printf '[attr]u merge=union\\na.txt u\\n' > .gitattributes"

# The default branch's own -merge or binary still keeps a file both sides change from merging,
# even where the changes don't overlap; the override would otherwise merge it.
unmergeable_case() { # name main-attributes, then the expected outcome: refused or merged
  check merge-main alice User; repos
  printf '%b' "$2" > "$T/up/.gitattributes"; seq 7 > "$T/up/f.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm attrs
  git -C "$T/work/branch" pull -q --no-rebase origin main
  sed -i 1s/1/B/ "$T/work/branch/f.txt"; git -C "$T/work/branch" commit -qam branch
  sed -i 7s/7/M/ "$T/up/f.txt"; git -C "$T/up" commit -qam main2; git -C "$T/work/branch" fetch -q origin
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  if [ "$3" = refused ]; then
    expect "merge: $1" '! ok && grep -qF "marks \`f.txt\` unmergeable" <<< "$(reason)" && [ ! -f "$T/work/branch/.git/MERGE_HEAD" ] && [ "$(head -n 1 "$T/work/branch/f.txt")$(tail -n 1 "$T/work/branch/f.txt")" = B7 ]'
  else
    expect "merge: $1" 'ok && [ "$(head -n 1 "$T/work/branch/f.txt")$(tail -n 1 "$T/work/branch/f.txt")" = BM ]'
  fi
}
unmergeable_case "the default branch's -merge on a file both sides change is refused" 'f.txt -merge\n' refused
unmergeable_case "the default branch's binary on a file both sides change is refused" '*.txt binary\n' refused
unmergeable_case "without it, separate changes to the same file merge" '*.md text\n' merged

check merge-main alice User; repos
printf '* text=auto\nmerge.txt text\n' > "$T/work/branch/.gitattributes"; git -C "$T/work/branch" add -A; git -C "$T/work/branch" commit -qm attrs
echo b > "$T/up/b.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm main2; git -C "$T/work/branch" fetch -q origin
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "merge: a .gitattributes with no merge attribute still merges" 'ok && [ -f "$T/work/branch/.git/MERGE_HEAD" ]'

# Lint: a stand-in actionlint; its findings are quoted fenced, and refuse (green).
lint() { # exit-code output
  check apply-patch alice User "[$c_good]"; repos
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  printf '#!/bin/sh\necho "%s"\nexit %s\n' "$2" "$1" > "$T/actionlint"; chmod +x "$T/actionlint"
  ACTIONLINT_BIN="$T/actionlint" VERSION=1.7.12 SHA256=x run_step "$wf" "Lint the changed workflows" branch
}
lint 1 'ci.yml:1:1: property x is not defined'
expect "lint: findings without backticks refuse, green" '[ "$rc" = 0 ] && ! ok && grep -q "property x is not defined" <<< "$(reason)"'
lint 0 ''
expect "lint: clean passes" '[ "$rc" = 0 ] && ok'

# Commit and push, to a scratch remote: the App's bot as author, the trailers, no force.
push_case() {
  check apply-patch alice User "[$c_good]"; repos
  git -C "$T/up" checkout -q --detach   # let the scratch remote take pushes to any branch
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  fx "users/acme-pusher%5Bbot%5D" '{"id":42}'
}
push_case
PUSH_TOKEN=secret SLUG=acme-pusher SENDER_ID=7 run_step "$wf" "Commit and push" branch
log=$(git -C "$T/up" log -1 --format='%an <%ae>%n%B' agent/issue-5)
expect "push: landed on the branch" '[ "$rc" = 0 ] && [ "$(cat "$W/landed")" = "$(git -C "$T/up" rev-parse agent/issue-5)" ]'
expect "push: author is the App's bot" 'grep -qx "acme-pusher\[bot\] <42+acme-pusher\[bot\]@users.noreply.github.com>" <<< "$log"'
expect "push: patch sha and the person as trailers" 'grep -q "^Patch-SHA256: $(cat "$W/sha")$" <<< "$log" && grep -q "^Co-authored-by: alice <7+alice@" <<< "$log"'
expect "push: the token is never written to config" '! grep -rq secret "$T/work/branch/.git/config"'
push_case
echo moved > "$T/up/c.txt"; git -C "$T/up" add -A; git -C "$T/up" commit -qm moved; git -C "$T/up" update-ref refs/heads/agent/issue-5 HEAD
PUSH_TOKEN=secret SLUG=acme-pusher SENDER_ID=7 run_step "$wf" "Commit and push" branch
expect "push: a branch that moved is refused, not forced" '[ "$rc" = 0 ] && [ ! -s "$W/landed" ] && grep -q "refused the push" <<< "$(reason)" && git -C "$T/up" log -1 --format=%s agent/issue-5 | grep -qx moved'

# A patch already on the branch is refused as such, not as "doesn't apply".
check apply-patch alice User "[$c_good]"; repos
g() { git -C "$T/work/branch" "$@"; }
g apply --index "$W/patch.diff"; g commit -qm landed
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: already on the branch" '[ "$rc" = 0 ] && ! ok && grep -q "already on" <<< "$(reason)"'

# A valid patch whose result already appears elsewhere in the file (a hunk can match at
# an offset in reverse) still lands: the reverse check only explains a failed apply.
check apply-patch alice User "[$c_good]"; repos
f=.github/workflows/ci.yml
printf 'a\nb\nc\nkey: bar\nd\ne\nf\nx\na\nb\nc\nkey: foo\nd\ne\nf\n' > "$T/work/branch/$f"; g commit -qam blocks
sed -i '12s/foo/bar/' "$T/work/branch/$f"; g diff > "$W/patch.diff"; g checkout -q -- "$f"
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: a repeated block is not mistaken for already applied" 'ok && g diff --cached --name-only | grep -qx "$f"'
# The branch moved under the patch, and the patch's result happens to appear elsewhere in
# the file: the reverse check matches only at an offset, so the reason is "doesn't apply".
check apply-patch alice User "[$c_good]"; repos
printf 'a\nb\nc\nkey: bar\nd\ne\nf\nx\na\nb\nc\nkey: foo\nd\ne\nf\n' > "$T/work/branch/$f"; g commit -qam blocks
sed -i '12s/foo/bar/' "$T/work/branch/$f"; g diff > "$W/patch.diff"; g checkout -q -- "$f"
sed -i '12s/foo/baz/' "$T/work/branch/$f"; g commit -qam moved
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: a moved target is \"doesn't apply\", not \"already on\"" '! ok && grep -q "doesn.t apply" <<< "$(reason)"'
# A patch that applies but changes nothing is refused as such.
check apply-patch alice User "[$c_good]"; repos
printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1,2 +1,2 @@\n-name: ci\n+name: ci\n # usage:\n' "$f" "$f" "$f" "$f" > "$W/patch.diff"
run_step "$wf" "Apply the patch, or merge the default branch" branch
expect "apply: a no-op patch changes nothing" '[ "$rc" = 0 ] && ! ok && grep -q "changes nothing" <<< "$(reason)"'

# merge-main lints the merged workflows that differ from the default branch's, and records
# the commit it merged.
ODD="caf"$'\303\251'".yml"   # a workflow file name git would quote
merge_case() { # actionlint exit code
  check merge-main alice User; repos
  # The branch has its own workflow change (landed earlier); the default branch moves on.
  printf 'name: ci\n# usage:\n```\non: [push]\njobs: {}\n' > "$T/work/branch/.github/workflows/ci.yml"
  printf 'on: push\n' > "$T/work/branch/.github/workflows/$ODD"   # a non-ASCII name
  g add -A; g commit -qm "landed workflow change"
  echo b > "$T/up/b.txt"; echo 'on: push' > "$T/up/.github/workflows/main-only.yml"
  git -C "$T/up" add -A; git -C "$T/up" commit -qm main2; g fetch -q origin
  # A tag named like the remote-tracking ref, at the branch's base: must not be what merges.
  g tag origin/main "$(g merge-base HEAD refs/remotes/origin/main)"
  git -C "$T/up" checkout -q --detach   # let the scratch remote take pushes to any branch
  run_step "$wf" "Apply the patch, or merge the default branch" branch
  ok || echo "merge_case: the merge itself was refused: $(reason)"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/linted"\necho "ci.yml:5:1: bad"\nexit %s\n' "$T" "$1" > "$T/actionlint"; chmod +x "$T/actionlint"   # one argument per line, verbatim
  ACTIONLINT_BIN="$T/actionlint" VERSION=1.7.12 SHA256=x run_step "$wf" "Lint the changed workflows" branch
}
merge_case 1
expect "merge lint: the combined workflow is linted, and a finding refuses" \
  '[ "$rc" = 0 ] && grep -qx ".github/workflows/ci.yml" "$T/linted" && ! ok && grep -q "the merged workflows" <<< "$(reason)"'
expect "merge lint: the refusal says a finding may be the branch's own" 'grep -q "branch.s own workflow change" <<< "$(reason)"'
expect "merge lint: an unusual file name reaches actionlint unquoted" 'grep -qxF ".github/workflows/$ODD" "$T/linted"'
expect "merge lint: the default branch's own workflow change is not linted" '! grep -q "main-only.yml" "$T/linted"'
merge_case 0
fx "users/acme-pusher%5Bbot%5D" '{"id":42}'
PUSH_TOKEN=secret SLUG=acme-pusher SENDER_ID=7 run_step "$wf" "Commit and push" branch
expect "merge push: two parents and a Merged-Main trailer" \
  '[ -s "$W/landed" ] && [ "$(git -C "$T/up" rev-list --parents -n1 agent/issue-5 | wc -w)" = 3 ] \
   && git -C "$T/up" log -1 --format=%B agent/issue-5 | grep -qx "Merged-Main: $(git -C "$T/up" rev-parse main)"'
expect "merge: a tag named origin/main is not what merges" 'git -C "$T/up" merge-base --is-ancestor main agent/issue-5'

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
