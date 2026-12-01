#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # `expect` evals its condition later: single quotes, and helpers and variables used only there, are deliberate
# release-prepare.yml: the script's refusals stop it before any token or push; a release is
# one commit on release/vX.Y.Z by the App's bot, and a pull request with the section as body.
# Offline: a scratch "origin" (a bare repository), the stub gh.
set -euo pipefail
# shellcheck source=tests/lib/harness.sh
. "$(dirname "$0")/lib/harness.sh"
wf=.github/workflows/release-prepare.yml
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export VERSION TOKEN=t PUSH_TOKEN=app-secret SLUG=acme-release DEFAULT=main ACTOR=alice CLIENT_ID=123 HAS_KEY=true
leak=$(printf 'x-access-token:%s' app-secret | base64 | tr -d '\n')   # the token as git's auth header would carry it

entries='- **First change.** It does a thing.'
# A scratch origin: this repository's starter, README, release script and pin check, a
# CHANGELOG whose newest release is 0.5.0 (tagged) with $entries under Unreleased. The
# workflow's checkout is a clone of it, in $T/work.
origin() {
  new_case; local src="$T/src"; O="$T/origin.git"
  mkdir -p "$src/starter/.github" "$src/tests" "$src/scripts"
  cp -R "$root/starter/.github/workflows" "$src/starter/.github/"
  cp "$root/README.md" "$src/"; cp "$root/tests/release.sh" "$src/tests/"; cp "$root/scripts/release.py" "$src/scripts/"
  sed -i -E 's#(handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml)@[^ ]+#\1@v0.5.0#' \
    "$src"/starter/.github/workflows/*.yml "$src/README.md"
  sed -i -E 's#such as `@v[0-9.]+`#such as `@v0.5.0`#' "$src/README.md"
  printf '# Changelog\n\n## Unreleased\n\n%s\n\n## 0.5.0\n\n- five\n' "$entries" > "$src/CHANGELOG.md"
  git -C "$src" init -q -b main; git -C "$src" add -A; git -C "$src" commit -qm base; git -C "$src" tag v0.5.0
  git init -q --bare -b main "$O"; git -C "$src" push -q "$O" main v0.5.0
  rmdir "$T/work"; git clone -q "$O" "$T/work"
  fx "users/acme-release%5Bbot%5D" '{"id":42}'
}

# A release: prepared, then one commit by the App's bot, pushed, and the pull request opened.
origin; VERSION=0.6.0
run_step "$wf" "Prepare the release"
expect "prepare: succeeds" '[ "$rc" = 0 ]'
run_step "$wf" "Push and open the pull request"
log=$(git -C "$O" log -1 --format='%an <%ae>%n%s' release/v0.6.0 2>/dev/null || true)
expect "push: release/v0.6.0 is one commit on main" \
  '[ "$rc" = 0 ] && [ "$(git -C "$O" rev-list --count main..release/v0.6.0)" = 1 ]'
expect "push: by the App's bot" 'grep -qx "acme-release\[bot\] <42+acme-release\[bot\]@users.noreply.github.com>" <<< "$log"'
expect "push: the commit is the release" 'grep -qx "Release 0.6.0" <<< "$log" \
  && git -C "$O" show release/v0.6.0:CHANGELOG.md | grep -qx "## 0.6.0" \
  && git -C "$O" show release/v0.6.0:starter/.github/workflows/agent-qa.yml | grep -q "qa.yml@v0.6.0"'
expect "push: the App's token is never written to config, in plain or as a header" \
  '! grep -qE "app-secret|$leak|extraheader" "$T/work/.git/config"'
expect "push: nor into the commit or the PR body" \
  '! git -C "$O" log -p release/v0.6.0 | grep -qE "app-secret|$leak" && ! grep -qE "app-secret|$leak" "$T/body.md"'
expect "push: the commit holds every change (README too), and the tree is clean after" \
  'git -C "$O" show release/v0.6.0:README.md | grep -qF "such as \`@v0.6.0\`" && [ -z "$(git -C "$T/work" status --porcelain)" ]'
pr() { jq -e "$1" "$CALLS" > /dev/null; }
expect "pr: opened against main from the release branch" \
  'pr '"'"'select(.args[0:2] == ["pr","create"]) | .args as $a | ($a | index("--base")) as $b | ($a | index("--head")) as $h | $a[$b+1] == "main" and $a[$h+1] == "release/v0.6.0"'"'"''
expect "pr: titled, with the section and the merge advice as its body" \
  'pr '"'"'select(.args[0:2] == ["pr","create"]) | .args | index("Release 0.6.0")'"'"' \
   && grep -qF -- "$entries" "$T/body.md" && grep -q "merge commit or a squash" "$T/body.md"'

# Started from another branch: the where job says so.
new_case; REF=refs/heads/feature DEFAULT=main run_step "$wf" "Started from the default branch"
expect "another branch: red, says where to start it" '[ "$rc" != 0 ] && grep -q "Start release-prepare from main" "$T/stdout"'
new_case; REF=refs/heads/main DEFAULT=main run_step "$wf" "Started from the default branch"
expect "the default branch: passes" '[ "$rc" = 0 ]'
# The App not set up: said before anything else.
origin; VERSION=0.6.0; CLIENT_ID='' run_step "$wf" "Prepare the release"
expect "no App: red, says how to set it up" '[ "$rc" != 0 ] && grep -q "release App isn.t set up" "$T/stdout" && [ -z "$(git -C "$T/work" status --porcelain)" ]'
origin; VERSION=0.6.0; HAS_KEY=false run_step "$wf" "Prepare the release"
expect "no App key: red" '[ "$rc" != 0 ] && grep -q "release App isn.t set up" "$T/stdout"'

# Refusals stop it at "Prepare the release": in CI the token and the push never run.
origin; VERSION=0.5.0; run_step "$wf" "Prepare the release"
expect "refuse a version that isn't newer" '[ "$rc" != 0 ] && grep -q "refused" "$T/stdout"'
origin; VERSION='0.6.0; echo injected'; run_step "$wf" "Prepare the release"
expect "refuse a malformed version" '[ "$rc" != 0 ] && ! grep -q "^injected" "$T/stdout"'
# A tag only on origin (pushed after the checkout) is seen through origin.
origin; VERSION=0.6.0
git -C "$O" tag v0.6.0 main
run_step "$wf" "Prepare the release"
expect "refuse a tag that exists on origin" '[ "$rc" != 0 ] && grep -q "v0.6.0 already exists" "$T/stdout"'
# A release branch already there (an earlier run's pull request), asked of the API.
origin; VERSION=0.6.0
fx "repos/o/r/git/ref/heads/release/v0.6.0" '{"ref":"refs/heads/release/v0.6.0"}'
run_step "$wf" "Prepare the release"
expect "refuse when release/v0.6.0 exists" '[ "$rc" != 0 ] && grep -q "already exists" "$T/stdout"'
# A branch that can't be told (an error other than a 404) is never assumed absent.
origin; VERSION=0.6.0
fx "repos/o/r/git/ref/heads/release/v0.6.0" 'oops'; fx_exit "repos/o/r/git/ref/heads/release/v0.6.0" 1
run_step "$wf" "Prepare the release"
expect "an unreadable branch: red" '[ "$rc" != 0 ] && grep -q "Couldn.t tell whether release/v0.6.0 exists" "$T/stdout"'
# The branch appears between the check and the push: never forced over.
origin; VERSION=0.6.0
run_step "$wf" "Prepare the release"
git -C "$O" branch release/v0.6.0 main; before=$(git -C "$O" rev-parse release/v0.6.0)
run_step "$wf" "Push and open the pull request"
expect "a branch that appeared meanwhile: red, untouched, no PR" \
  '[ "$rc" != 0 ] && [ "$(git -C "$O" rev-parse release/v0.6.0)" = "$before" ] && ! jq -e "select(.args[0:2] == [\"pr\",\"create\"])" "$CALLS" > /dev/null'

# The key's boundary is the `release` environment (default branch only), which only GitHub
# enforces: the job holding the key must name it, and no other workflow may name the key.
# release.yml's publish job is the one other holder: it creates the release tag, which the
# tag ruleset lets only the release App do. The same rule binds it.
envcheck=$(python3 - "$root" <<'PY'
import glob, sys, yaml
root = sys.argv[1]
holders = ("release-prepare.yml", "release.yml")
bad = []
for h in holders:
    wf = yaml.safe_load(open(f"{root}/.github/workflows/{h}"))
    bad += [f"{h}:{n}" for n, j in wf["jobs"].items() if "RELEASE_APP_PRIVATE_KEY" in str(j) and j.get("environment") != "release"]
    if h == "release.yml":  # its one holder is the publish job
        bad += [f"{h}:{n}" for n, j in wf["jobs"].items() if "RELEASE_APP_PRIVATE_KEY" in str(j) and n != "publish"]
others = [p for p in glob.glob(f"{root}/.github/workflows/*.yml")
          if p.rsplit("/", 1)[1] not in holders and "RELEASE_APP_PRIVATE_KEY" in open(p).read()]
print(" ".join(bad + others))
PY
)
T=$(mktemp -d); : > "$T/stdout"; CALLS=/dev/null
expect "the key is only in a job that uses the release environment" '[ -z "$envcheck" ] || { echo "  offending: $envcheck"; false; }'

[ "$fail" = 0 ] && echo "release prepare: all cases pass"
exit "$fail"
