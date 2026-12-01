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

1. Prepare the release pull request, either from GitHub or locally.
   - **From GitHub:** Actions → **release-prepare** → Run workflow on `main`, with the
     version. It runs the script below, commits its changes as one commit on
     `release/vX.Y.Z` as the release App's bot, and opens the pull request, with the
     section as its body; CI runs on it. It stops before pushing anything when the script
     refuses, or when `release/vX.Y.Z` already exists.
   - **Locally:** on a branch from `main`, run `scripts/release.py X.Y.Z`, commit the
     changes as one commit, and open the pull request.

   Either way, `scripts/release.py X.Y.Z` moves the entries under
   **Unreleased** into a new `## X.Y.Z` section (leaving **Unreleased** empty), moves every
   starter caller's pin and README's example to `@vX.Y.Z`, and runs `tests/release.sh` on
   the result. It refuses, changing nothing, when X.Y.Z isn't greater than the newest
   release, when **Unreleased** is empty, or when the tag `vX.Y.Z` already exists.
2. Merge the pull request with a merge commit or a squash. The tag goes on the commit
   that introduced the heading, so a rebase merge of a release split over several commits
   would tag one without its pins.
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

The tag and the release are created with the release App's token, by `release.yml`'s
`publish` job, which runs in the `release` environment only when there is a release to
make. `GITHUB_TOKEN` isn't on the tag ruleset's bypass list (the settings don't offer
it), so this is what lets the `v*` tag ruleset restrict creations: put the release App on
that ruleset's bypass list (**Always allow**), and nothing else. The bypass covers every
rule in the ruleset and every token the App mints, so `release.yml`'s token and
**release-prepare**'s could also create, move or delete a `v*` tag. Neither does, and the
App's key reaches only runs on the default branch.

**The release App**, once, for **release-prepare** and `release.yml`'s `publish` job: a
pull request opened with `GITHUB_TOKEN` starts no workflow, so CI would never run on it.
Create a GitHub App with
**Contents** and **Pull requests** read and write (nothing else: the release edits
`starter/`, not `.github/workflows/`), no webhook, installed on this repository only. In
**Settings → Environments**, create an environment named `release` whose **Deployment
branches and tags** are the default branch only, and put the App's Client ID in its
variable `RELEASE_APP_CLIENT_ID` and a private key in its secret `RELEASE_APP_PRIVATE_KEY`.
Not repository-level: a dispatch runs the workflow file from the branch it was started
on, so anyone with write access could push an edited copy that prints a repository
secret; an environment secret reaches only runs on the default branch. Keep the App off
the branch ruleset's bypass list: its pull request still needs a person's review. Put it
on the tag ruleset's bypass list only (above): it creates the release tag. Anyone
with write access can start the workflow; what ships is still decided at that review and
merge.
