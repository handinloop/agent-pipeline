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
# A pin the script can't rewrite fails tests/release.sh on the result: every file is put back.
tree "$entries"
sed -i "s#spec-pin.yml@v0.5.0#spec-pin.yml@'v0.5.0'#" "$D/starter/.github/workflows/agent-spec-pin.yml"; git -C "$D" commit -qam odd
release 0.6.0
expect "a result tests/release.sh rejects is put back" '[ "$rrc" != 0 ] && unchanged && grep -q "put back" "$D/.out"'

# release.yml, on a tree as it is after the release PR merges.
tagstep() { # runs the step on $D's tree
  new_case; cp -R "$D"/. "$T/work/"
  SHA=0123456789abcdef0123456789abcdef01234567 GH_TOKEN=t run_step "$wf" "Tag the newest release"
}
created() { jq -e 'select(.args[0:2] == ["release","create"])' "$CALLS" > /dev/null; }
tree "$entries"; release 0.6.0
# AC-3: no tag yet: one call tags the pushed commit, with the section as the notes.
tagstep
expect "tag: creates v0.6.0 on the pushed commit" \
  '[ "$rc" = 0 ] && jq -e "select(.args[0:3] == [\"release\",\"create\",\"v0.6.0\"]) | .args | index(\"0123456789abcdef0123456789abcdef01234567\")" "$CALLS" > /dev/null'
expect "tag: the notes are the 0.6.0 section" '[ "$(sed "/./,\$!d" "$T/notes.md")" = "$(printf "%s\n" "$entries")" ]'
# AC-4: the tag exists: nothing.
new_case; cp -R "$D"/. "$T/work/"; fx "repos/o/r/git/ref/tags/v0.6.0" '{"ref":"refs/tags/v0.6.0"}'
SHA=abc GH_TOKEN=t run_step "$wf" "Tag the newest release"
expect "tag exists: nothing to do" '[ "$rc" = 0 ] && ! created && grep -q "already exists" "$T/stdout"'
# A tag that can't be read (not a 404) is never assumed missing.
new_case; cp -R "$D"/. "$T/work/"; fx "repos/o/r/git/ref/tags/v0.6.0" 'oops'; fx_exit "repos/o/r/git/ref/tags/v0.6.0" 1
SHA=abc GH_TOKEN=t run_step "$wf" "Tag the newest release"
expect "unreadable tag: red, no tag" '[ "$rc" != 0 ] && ! created'
# AC-5: tests/release.sh fails: red, no tag.
sed -i 's#qa.yml@v0.6.0#qa.yml@v0.5.0#' "$D/starter/.github/workflows/agent-qa.yml"
tagstep
expect "pins don't match: red, no tag" '[ "$rc" != 0 ] && ! created && grep -q "is not tagged" "$T/stdout"'

[ "$fail" = 0 ] && echo "release flow: all cases pass"
exit "$fail"
