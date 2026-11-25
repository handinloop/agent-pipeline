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
6. **Docs follow the code.** A change to an input, label, secret or behaviour updates the
   docs in the same pull request. `docs/reference.md` is generated.

## Before you open a pull request

```bash
pip install actionlint-py shellcheck-py pyyaml
actionlint .github/workflows/*.yml starter/.github/workflows/*.yml
shellcheck scripts/*.sh tests/*.sh starter/.claude/hooks/*.sh
bash tests/paths.sh && bash tests/hook.sh
python3 scripts/gen-reference.py --check
```

The `selftest` workflow runs the same checks.

## Releases

Maintainers tag `vX.Y.Z`, then move the major tag (`v0`) to it, and note the change in
CHANGELOG.md. A change that alters inputs, secrets, labels or required setup is called
out under **Upgrading**.
