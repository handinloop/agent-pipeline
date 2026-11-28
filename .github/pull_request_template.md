Closes #

## What changed

## The gates and tokens

<!-- Which job holds which token or permission, and whether any gate a person holds
changes. "No change" is a fine answer. CONTRIBUTING.md's design rules apply. -->

## Upgrading

<!-- Inputs, secrets, labels, permissions or setup callers must change; "none" if none.
Repeat it under Upgrading in CHANGELOG.md. -->

## Checks

<!-- As selftest runs them (CONTRIBUTING.md). Name anything skipped and why. -->

- [ ] actionlint and `shellcheck -x`
- [ ] every `tests/*.sh`, and a test for the change that fails without it
- [ ] `scripts/gen-reference.py --check` and `scripts/gen-wif.py --check`
- [ ] docs and CHANGELOG follow the code
