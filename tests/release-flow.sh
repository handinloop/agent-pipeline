#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# scripts/release.py prepares a release, and release.yml tags its merge (issue #15).
# Offline: a scratch tree with its own CHANGELOG, and the stub gh.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/release.yml
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

entries='- **First change.** It does a thing.

- **Second change.**
  - with a sub-point'
# A scratch tree: this repository's starter and README pinned at v0.5.0, a CHANGELOG whose
# newest release is 0.5.0 with $1 under Unreleased, and tests/release.sh. A git repo, so
# "changes nothing" can be read from git status.
tree() { # unreleased-text
  D=$(mktemp -d)
  mkdir -p "$D/starter/.github" "$D/tests"
  cp -R "$root/starter/.github/workflows" "$D/starter/.github/"
  cp "$root/README.md" "$D/README.md"; cp "$root/tests/release.sh" "$D/tests/release.sh"
  sed -i -E 's#(handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml)@[^ ]+#\1@v0.5.0#' \
    "$D"/starter/.github/workflows/*.yml "$D/README.md"
  sed -i -E 's#such as `@v[0-9.]+`#such as `@v0.5.0`#' "$D/README.md"
  printf '# Changelog\n\n## Unreleased\n\n%s\n\n## 0.5.0\n\n- five\n\n## 0.4.0\n\n- four\n' "$1" > "$D/CHANGELOG.md"
  git -C "$D" init -q -b main && git -C "$D" add -A && git -C "$D" commit -qm base
}
release() { set +e; python3 "$root/scripts/release.py" "$1" --root "$D" > "$D/.out" 2>&1; rrc=$?; set -e; }
unchanged() { [ -z "$(git -C "$D" status --porcelain -- . ':!.out')" ]; }
T=$(mktemp -d); : > "$T/stdout"; CALLS=/dev/null   # expect() prints these on a failure

# AC-1: a release moves Unreleased into ## X.Y.Z and every pin, and release.sh passes.
tree "$entries"; release 0.6.0
expect "release: succeeds" '[ "$rrc" = 0 ] || { cat "$D/.out"; false; }'
expect "release: an empty Unreleased above the new section" \
  'awk "/^## /{print}" "$D/CHANGELOG.md" | head -3 | tr "\n" "|" | grep -qx "## Unreleased|## 0.6.0|## 0.5.0|"'
expect "release: the section holds exactly the Unreleased entries" \
  '[ "$(awk "/^## 0.6.0\$/{on=1;next} on&&/^## /{exit} on" "$D/CHANGELOG.md" | sed "/./,\$!d")" = "$(printf "%s\n" "$entries")" ]'
expect "release: Unreleased is empty" '[ -z "$(awk "/^## Unreleased\$/{on=1;next} on&&/^## /{exit} on&&NF" "$D/CHANGELOG.md")" ]'
expect "release: every pin is @v0.6.0" \
  '! grep -rhoE "handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml@[^ ]+" "$D/starter" "$D/README.md" | grep -v "@v0\.6\.0\$" && grep -qF "such as \`@v0.6.0\`" "$D/README.md"'
expect "release: tests/release.sh passes on the result" 'bash "$D/tests/release.sh" "$D" > /dev/null'

# AC-2: refusals change nothing.
for v in 0.5.0 0.4.9 0.6; do
  tree "$entries"; release "$v"
  expect "refuse $v: non-zero, nothing changed" '[ "$rrc" != 0 ] && unchanged && grep -q "refused" "$D/.out"'
done
tree ""; release 0.6.0
expect "refuse an empty Unreleased" '[ "$rrc" != 0 ] && unchanged && grep -q "Unreleased. is empty" "$D/.out"'
tree "$entries"; git -C "$D" tag v0.6.0; release 0.6.0
expect "refuse a local tag that exists" '[ "$rrc" != 0 ] && unchanged && grep -q "v0.6.0 already exists" "$D/.out"'
tree "$entries"; git init -q --bare "$D.remote"; git -C "$D" push -q "$D.remote" main
git -C "$D" tag v0.6.0; git -C "$D" push -q "$D.remote" v0.6.0; git -C "$D" tag -d v0.6.0 > /dev/null
git -C "$D" remote add origin "$D.remote"; release 0.6.0
expect "refuse a tag that exists only on origin" '[ "$rrc" != 0 ] && unchanged && grep -q "v0.6.0 already exists" "$D/.out"'
tree "$entries"; release 0.06.0
expect "refuse a version with a leading zero" '[ "$rrc" != 0 ] && unchanged'
tree $'  \n\t'; release 0.6.0
expect "refuse an Unreleased of only whitespace" '[ "$rrc" != 0 ] && unchanged && grep -q "Unreleased. is empty" "$D/.out"'
tree "$entries"; sed -i 's/$/\r/' "$D/CHANGELOG.md"; git -C "$D" commit -qam crlf; release 0.6.0
expect "refuse a CRLF CHANGELOG" '[ "$rrc" != 0 ] && unchanged && grep -q "CR line endings" "$D/.out"'
tree "$entries"; sed -i 's/$/\r/' "$D/starter/.github/workflows/agent-qa.yml"; git -C "$D" commit -qam crlf; release 0.6.0
expect "refuse a CRLF starter file" '[ "$rrc" != 0 ] && unchanged && grep -q "agent-qa.yml has CR line endings" "$D/.out"'
# A pin the script can't rewrite fails tests/release.sh on the result: every file is put back.
tree "$entries"
sed -i "s#spec-pin.yml@v0.5.0#spec-pin.yml@'v0.5.0'#" "$D/starter/.github/workflows/agent-spec-pin.yml"; git -C "$D" commit -qam odd
release 0.6.0
expect "a result tests/release.sh rejects is put back" '[ "$rrc" != 0 ] && unchanged && grep -q "put back" "$D/.out"'

# release.yml, on $D's history: the release commit, then whatever was pushed after it.
tagstep() { # [sha] runs the step on a copy of $D (its .git included), for that pushed commit
  new_case; cp -R "$D"/. "$T/work/"
  SHA=${1:-$(git -C "$D" rev-parse HEAD)} TOKEN=t run_step "$wf" "Decide the release"
}
# The tag job only decides: it hands the release to the publish job in its outputs, and never
# creates a tag or a release itself (it has only a read-only token).
created() { grep -q "^tag=" "$T/output" 2>/dev/null || jq -e 'select(.args[0] == "release")' "$CALLS" > /dev/null; }
target_is() { grep -qx "tag=v0.6.0" "$T/output" && grep -qx "target=$1" "$T/output" && ! jq -e 'select(.args[0] == "release")' "$CALLS" > /dev/null; }
# The notes output, read back as GitHub would: the lines between `notes<<D` and `D`.
notes_out() { awk '/^notes<</{d=substr($0,8); on=1; next} on && $0==d {exit} on' "$T/output"; }
released() { # a tree whose release PR merged as $R1
  tree "$entries"; release 0.6.0; git -C "$D" commit -qam "Release 0.6.0"; R1=$(git -C "$D" rev-parse HEAD)
}
# AC-3: no tag yet: one call tags the release commit, with the section as the notes.
released; tagstep
expect "tag: creates v0.6.0 on the release commit" '[ "$rc" = 0 ] && target_is "$R1"'
expect "tag: the notes are the 0.6.0 section" '[ "$(sed "/./,\$!d" "$T/notes.md")" = "$(printf "%s\n" "$entries")" ]'
expect "tag: the notes output is the notes, byte for byte" 'notes_out | cmp -s - "$T/notes.md" && grep -q "^notes<<NOTES_[0-9a-f]\{32\}\$" "$T/output"'
# A later push (its run replaced the release's, or the release's run failed) still tags the
# release commit: not the later work, whose entry sits under Unreleased.
released
sed -i 's/^## Unreleased$/## Unreleased\n\n- **Later work.**/' "$D/CHANGELOG.md"; echo later > "$D/later.txt"
git -C "$D" add -A; git -C "$D" commit -qm "later work"
printf '## 0.7.0-rc1\n\n- a draft\n\n' > "$D/rc"; sed -i "/^## 0.6.0\$/e cat $D/rc" "$D/CHANGELOG.md"; rm "$D/rc"
git -C "$D" commit -qam "a draft heading with a suffix"
sed -i 's/^- \*\*Second change\.\*\*$/- **Second change, reworded later.**/' "$D/CHANGELOG.md"; git -C "$D" commit -qam "reword 0.6.0"
tagstep
expect "a later push still tags the release commit" '[ "$rc" = 0 ] && target_is "$R1"'
expect "a later push: the notes are still the 0.6.0 section" '[ "$(sed "/./,\$!d" "$T/notes.md")" = "$(printf "%s\n" "$entries")" ]'
# AC-4: the tag exists: nothing.
released; new_case; cp -R "$D"/. "$T/work/"; fx "repos/o/r/git/ref/tags/v0.6.0" '{"ref":"refs/tags/v0.6.0"}'
SHA=$R1 TOKEN=t run_step "$wf" "Decide the release"
expect "tag exists: nothing to do" '[ "$rc" = 0 ] && ! created && grep -q "already exists" "$T/stdout"'
# A tag that can't be read (not a 404) is never assumed missing.
new_case; cp -R "$D"/. "$T/work/"; fx "repos/o/r/git/ref/tags/v0.6.0" 'oops'; fx_exit "repos/o/r/git/ref/tags/v0.6.0" 1
SHA=$R1 TOKEN=t run_step "$wf" "Decide the release"
expect "unreadable tag: red, no tag" '[ "$rc" != 0 ] && ! created'
# AC-5: the release commit's pins don't match: red, no tag, even once a later push fixes them.
tree "$entries"; release 0.6.0
sed -i 's#qa.yml@v0.6.0#qa.yml@v0.5.0#' "$D/starter/.github/workflows/agent-qa.yml"; git -C "$D" commit -qam "Release 0.6.0, a pin left behind"
tagstep
expect "pins don't match: red, no tag" '[ "$rc" != 0 ] && ! created && grep -q "is not tagged" "$T/stdout"'
sed -i 's#qa.yml@v0.5.0#qa.yml@v0.6.0#' "$D/starter/.github/workflows/agent-qa.yml"; git -C "$D" commit -qam "fix the pin"
tagstep
expect "a later fix doesn't make the bad release commit taggable" '[ "$rc" != 0 ] && ! created'

# History shapes the walk exists for.
# The heading arrives through a merge commit: the commit that wrote it isn't first-parent.
tree "$entries"; g() { git -C "$D" "$@"; }
g checkout -q -b rel; release 0.6.0; g commit -qam "Release 0.6.0"; g checkout -q main
echo other > "$D/other.txt"; g add -A; g commit -qm "other work"
g merge -q --no-ff rel -m "Merge the release"; M=$(g rev-parse HEAD)
tagstep
expect "merge commit: tags the merge" '[ "$rc" = 0 ] && target_is "$M"'
# The heading removed, then added again: the re-add is the release.
released; cp "$D/CHANGELOG.md" "$D/.cl"
g show HEAD~1:CHANGELOG.md > "$D/CHANGELOG.md"; g commit -qam "back out the heading"
cp "$D/.cl" "$D/CHANGELOG.md"; rm "$D/.cl"; g commit -qam "Release 0.6.0 again"; R3=$(g rev-parse HEAD)
tagstep
expect "removed and re-added: tags the re-add" '[ "$rc" = 0 ] && target_is "$R3"'
# Older commits have no CHANGELOG.md at all.
tree "$entries"; g rm -q --cached CHANGELOG.md; g commit -q --amend -m "base, no changelog"
release 0.6.0; g add -A; g commit -qm "Release 0.6.0, the first changelog"; R1=$(g rev-parse HEAD)
tagstep
expect "no CHANGELOG.md before: tags the commit that added it" '[ "$rc" = 0 ] && target_is "$R1"'
# A release split over two commits and rebase-merged: the heading's commit lacks the pins.
tree "$entries"; release 0.6.0; g commit -qm "changelog" -- CHANGELOG.md; g commit -qam "pins"
tagstep
expect "rebase-merged split release: red, no tag, says why" '[ "$rc" != 0 ] && ! created && grep -q "rebase-merged" "$T/stdout"'

# Nits: a section of blank lines, and a CRLF CHANGELOG, are red rather than a release.
tree "$entries"; release 0.6.0
python3 - "$D/CHANGELOG.md" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
open(p, "w").write(re.sub(r"(## 0\.6\.0\n).*?(\n## 0\.5\.0)", r"\1\n\n\2", s, flags=re.S))
PY
g commit -qam "Release 0.6.0, empty"
tagstep
expect "empty section: red, no tag" '[ "$rc" != 0 ] && ! created && grep -q "section is empty" "$T/stdout"'
released; sed -i 's/$/\r/' "$D/CHANGELOG.md"; g commit -qam crlf
tagstep
expect "CRLF CHANGELOG: red, no tag" '[ "$rc" != 0 ] && ! created && grep -q "CR line endings" "$T/stdout"'

# The publish job: the release App's token creates the tag and the release, from the tag
# job's outputs, and refuses anything that isn't a release tag, a commit and some notes.
C=0123456789abcdef0123456789abcdef01234567
pub() { new_case; TAG=$1 TARGET=$2 NOTES=$3 GH_TOKEN=ghs_app run_step "$wf" "Create the tag and the release"; }
# NOTES as GitHub hands it on: the notes file without its last newline, a leading blank line kept.
pub v0.6.0 "$C" $'\n- **First change.**\n- second'
expect "publish: one call creates the tag on the target, titled by it, with the notes" \
  '[ "$rc" = 0 ] && [ "$(wc -l < "$CALLS")" = 1 ] && jq -e --arg c "$C" '"'"'.args | .[0:3] == ["release","create","v0.6.0"] and (index("--target") as $i | .[$i+1] == $c) and (index("-R") as $i | .[$i+1] == "o/r") and (index("--title") as $i | .[$i+1] == "v0.6.0")'"'"' "$CALLS" > /dev/null && cmp -s "$T/notes.md" <(printf -- "\n- **First change.**\n- second\n")'
for bad in "v0.6 $C" "v0.6.0; $C" "0.6.0 $C" "v0.6.0 main" "v0.6.0 ${C:0:12}" "v0.6.0 $C-"; do
  pub "${bad% *}" "${bad#* }" "notes"
  expect "publish: refuses '$bad': red, nothing created" '[ "$rc" != 0 ] && [ ! -s "$CALLS" ]'
done
pub v0.6.0 "$C" ""
expect "publish: refuses empty notes" '[ "$rc" != 0 ] && [ ! -s "$CALLS" ]'

# The wiring: the tag job only reads; the publish job runs only with a release to make, in
# the release environment, with the App's token (contents only) and no GITHUB_TOKEN.
python3 - "$root/$wf" <<'PY' || fail=1
import sys, yaml
w = yaml.safe_load(open(sys.argv[1])); j = w["jobs"]; bad = []
tag, pub = j["tag"], j.get("publish") or {}
if tag.get("permissions") != {"contents": "read"}: bad.append(f"tag job permissions: {tag.get('permissions')}")
if "environment" in tag: bad.append("the tag job is in an environment: every push to main would deploy to it")
for k in ("tag", "target", "notes"):
    if tag.get("outputs", {}).get(k) != "${{ steps.check.outputs.%s }}" % k: bad.append(f"tag job output {k}")
if pub.get("needs") != "tag" or pub.get("if") != "needs.tag.outputs.tag != ''": bad.append(f"publish runs without a release: {pub.get('needs')!r} {pub.get('if')!r}")
on = w.get(True) or w.get("on")
if on != {"push": {"branches": ["main"]}}: bad.append(f"release.yml runs on more than a push to main: {on}")
if pub.get("environment") != "release": bad.append(f"publish environment: {pub.get('environment')!r}")
if pub.get("permissions") != {}: bad.append(f"publish GITHUB_TOKEN permissions: {pub.get('permissions')}")
steps = pub.get("steps", [])
app = [s for s in steps if s.get("id") == "app"]
if not app or not app[0].get("uses", "").startswith("actions/create-github-app-token@") or app[0].get("with", {}).get("permission-contents") != "write" \
   or app[0]["with"].get("client-id") != "${{ vars.RELEASE_APP_CLIENT_ID }}" or app[0]["with"].get("private-key") != "${{ secrets.RELEASE_APP_PRIVATE_KEY }}":
    bad.append("publish: the release App's token, contents only")
create = [s for s in steps if s.get("name") == "Create the tag and the release"]
env = create[0].get("env", {}) if create else {}
if env.get("GH_TOKEN") != "${{ steps.app.outputs.token }}": bad.append("publish: create uses the App's token")
for k in ("tag", "target", "notes"):
    if env.get(k.upper()) != "${{ needs.tag.outputs.%s }}" % k: bad.append(f"publish: {k.upper()} isn't the tag job's {k}")
if app and app[0].get("with", {}).get("repositories") != "${{ github.event.repository.name }}": bad.append("publish: the token isn't limited to this repository")
if "github.token" in yaml.safe_dump(pub): bad.append("publish uses GITHUB_TOKEN")
for b in bad: print("FAIL:", b)
sys.exit(1 if bad else 0)
PY

[ "$fail" = 0 ] && echo "release flow: all cases pass"
exit "$fail"
