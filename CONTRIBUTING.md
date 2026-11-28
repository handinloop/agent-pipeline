# Contributing

Thanks for helping. A few rules keep the pipeline safe to run.

## Design rules

1. **No agent code in route or publish jobs.** Those jobs hold the write tokens. They may
   read agent output only as data (from artifacts), never run it.
2. **Routing trusts only `github-actions[bot]`.** Never add a check that trusts an App's
   comment, a PR's own files, or the latest comment by anyone.
3. **Least privilege per job.** Declare `permissions:` on every job; scope App tokens with
   `permission-*` inputs.
4. **Pin every action by full commit SHA**, with the version in a comment.
5. **A correct refusal ends green**, with a comment saying why. Red means broken.
6. **Never edit a `-wif.yml` file.** It is generated from its source by
   `scripts/gen-wif.py`: edit the source, then run the script.
7. **Docs follow the code.** A change to an input, label, secret or behaviour updates the
   docs in the same pull request. `docs/reference.md` is generated.

## Before you open a pull request

```bash
pip install actionlint-py shellcheck-py pyyaml
actionlint .github/workflows/*.yml starter/.github/workflows/*.yml
shellcheck -x scripts/*.sh tests/*.sh tests/lib/*.sh starter/.claude/hooks/*.sh
fail=0; for t in tests/*.sh; do bash "$t" || fail=1; done; echo "tests failed: $fail"
python3 scripts/gen-reference.py --check
python3 scripts/gen-wif.py --check
```

The `selftest` workflow runs the same checks.

## Releases

A release is one pull request. Two calls stay a person's: choosing the version (does the
change alter inputs, secrets, labels or required setup? then callers need an
**Upgrading callers:** line in its CHANGELOG entry), and merging. The rest is mechanical:

1. On a branch from `main`, run `scripts/release.py X.Y.Z`. It moves the entries under
   **Unreleased** into a new `## X.Y.Z` section (leaving **Unreleased** empty), moves every
   starter caller's pin and README's example to `@vX.Y.Z`, and runs `tests/release.sh` on
   the result. It refuses, changing nothing, when X.Y.Z isn't greater than the newest
   release, when **Unreleased** is empty, or when the tag `vX.Y.Z` already exists.
2. Commit the changes as one commit, open the pull request, and merge it with a merge
   commit or a squash. The tag goes on the commit that introduced the heading, so a
   rebase merge of a release split over several commits would tag one without its pins.
3. `.github/workflows/release.yml` then tags `vX.Y.Z` on the commit that introduced the
   `## X.Y.Z` heading (the release merge, even when a later push's run is the one that
   tags it) and creates the GitHub release, with that commit's `## X.Y.Z` section as its
   notes. It runs on every push to `main`, does nothing once the newest release's tag
   exists, never moves a tag, and fails without tagging if `tests/release.sh` fails on
   that commit. A later fix doesn't change that commit, so cut a new release instead: add
   an Unreleased entry saying what it fixes (the script refuses an empty one), then run
   the script for the next version. The untagged `## X.Y.Z` section stays in the CHANGELOG.
   The release notes are that commit's section: a rewording merged after it isn't in them,
   so edit the release on GitHub if it matters.

Between releases the starter pins the last release, so a starter change that needs new
workflow code (a new input, say) waits for the release pull request that moves the pins.

Don't create a release tag yourself: a tag made before its release pull request merges ships
without its CHANGELOG section and with the starter pinning the previous release (as
`v0.6.0` did), and `release.yml` then does nothing, since the tag exists: it neither
moves the tag nor creates a release with the CHANGELOG section as its notes.

There is no moving major tag (`v0`): callers pin a release tag or its commit SHA, and
move only after reading the CHANGELOG.

If a tag ruleset protects `v*`, let the workflow's identity (GitHub Actions) create tags,
and keep moving and deleting them blocked.
