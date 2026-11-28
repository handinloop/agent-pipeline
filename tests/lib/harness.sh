#!/usr/bin/env bash
# shellcheck disable=SC2034  # rc, fail, T, FX and CALLS are read by the test that sources this
# Shared helpers for the step tests: run one workflow step's `run:` script offline, with
# tests/lib/gh standing in for the gh CLI. Source this file.
#   new_case                     a fresh $T (RUNNER_TEMP), $FX (fixtures) and $CALLS
#   fx <key> <json>              a fixture for tests/lib/gh (key: API path or `pr_list`)
#   fx_exit <key> <code>         the exit code tests/lib/gh answers that key with
#   run_step <workflow> <step> [dir]  runs the step in $T/work[/dir] with GITHUB_* set; exit code in $rc
#   writes                       the logged writes, one JSON object per line
#   fetched_with_token           every `git fetch` the step ran sent this job's token (GH_TOKEN)
#   expect <description> <cond>  record a failure unless the bash condition holds
lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$lib/../.." && pwd)"
fail=0
new_case() {
  T=$(mktemp -d); FX="$T/fixtures"; CALLS="$T/calls.jsonl"
  mkdir -p "$FX" "$T/work" "$T/bin"; : > "$CALLS"
  ln -s "$lib/gh" "$T/bin/gh"
  # git, logging each fetch's extra header: a private repository refuses an anonymous fetch.
  # shellcheck disable=SC2016  # the script is written out literally
  printf '#!/usr/bin/env bash\na=("$@"); while [[ "${a[0]:-}" == -[Cc] ]]; do a=("${a[@]:2}"); done; if [ "${a[0]:-}" = fetch ]; then printf "%%s=%%s\\n" "${GIT_CONFIG_KEY_0:-}" "${GIT_CONFIG_VALUE_0:-}" >> "$GIT_FETCH_LOG"; fi\nexec "$REAL_GIT" "$@"\n' > "$T/bin/git"
  chmod +x "$T/bin/git"
}
REAL_GIT=$(command -v git)
fx() { printf '%s' "$2" > "$FX/$(printf '%s' "$1" | sed 's/[^A-Za-z0-9._-]/_/g').json"; }
fx_exit() { printf "%s" "$2" > "$FX/$(printf "%s" "$1" | sed "s/[^A-Za-z0-9._-]/_/g").exit"; }
run_step() {
  python3 "$lib/step.py" "$root/$1" "$2" > "$T/step.sh" || { fail=1; rc=99; return; }
  set +e
  (cd "$T/work/${3:-}" && PATH="$T/bin:$PATH" GH_FIXTURES="$FX" GH_CALLS="$CALLS" RUNNER_TEMP="$T" \
    GITHUB_REPOSITORY=o/r GITHUB_SERVER_URL=https://github.example GITHUB_RUN_ID=7 GITHUB_RUN_ATTEMPT=1 \
    GITHUB_OUTPUT="$T/output" GITHUB_STEP_SUMMARY="$T/summary" \
    GIT_FETCH_LOG="$T/fetches" REAL_GIT="$REAL_GIT" bash -e "$T/step.sh") < /dev/null > "$T/stdout" 2>&1
  rc=$?
  set -e
}
writes() { cat "$CALLS"; }
fetched_with_token() {
  local want; want="http.https://github.example/.extraheader=AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 -w0)"
  [ -s "$T/fetches" ] && ! grep -vqxF "$want" "$T/fetches" \
    && ! grep -rqs extraheader "$T/work/.git/config"   # never written to the checkout
}
expect() {
  if ! eval "$2"; then
    echo "FAIL: $1"; echo "  condition: $2"; echo "  step output:"; sed 's/^/    /' "$T/stdout"
    echo "  writes:"; sed 's/^/    /' "$CALLS"; fail=1
  fi
}
