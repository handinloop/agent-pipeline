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

A release is one pull request, then a tag:

1. In CHANGELOG.md, add a `## X.Y.Z` heading under **Unreleased** that takes its entries.
   A change that alters inputs, secrets, labels or required setup gets an
   **Upgrading callers:** line.
2. Move every starter caller's `@v…` and README's example to `@vX.Y.Z`.
   `tests/release.sh` fails until both match the newest `## X.Y.Z` heading.
3. Merge it and tag that merge commit `vX.Y.Z` straight away, so the tagged starter pins
   its own release (until the tag exists, `main`'s starter names a missing tag).

Between releases the starter pins the last release, so a starter change that needs new
workflow code (a new input, say) waits for the release pull request that moves the pins.

There is no moving major tag (`v0`): callers pin a release tag or its commit SHA, and
move only after reading the CHANGELOG.
