#!/usr/bin/env python3
"""Prepare a release pull request: scripts/release.py X.Y.Z [--root DIR]

Choosing X.Y.Z (does the change break callers?) and merging the pull request stay a
person's. This does the rest, in the working tree, for the person to commit:

- moves the entries under `## Unreleased` in CHANGELOG.md into a new `## X.Y.Z` section,
  leaving an empty `## Unreleased` above it;
- moves every `handinloop/agent-pipeline/.github/workflows/<x>.yml@...` pin in
  starter/.github/workflows/ and README.md to `@vX.Y.Z`, and README's "such as `@v...`"
  sentence with them;
- runs tests/release.sh on the result.

It refuses, changing nothing, when X.Y.Z isn't greater than the newest `## X.Y.Z` heading,
when Unreleased is empty, or when the tag vX.Y.Z already exists (locally, or on `origin`
when there is one). If tests/release.sh fails on the result, every file is put back.
After the pull request merges, .github/workflows/release.yml tags it.
"""

import argparse
import pathlib
import re
import subprocess
import sys

PIN = re.compile(r"(handinloop/agent-pipeline/\.github/workflows/[a-z-]+\.yml)@[^\s'\"]+")
SUCH_AS = re.compile(r"such as `@v[0-9]+\.[0-9]+\.[0-9]+`")
HEADING = re.compile(r"^## ([0-9]+)\.([0-9]+)\.([0-9]+)(?= |$)", re.M)   # as tests/release.sh reads it
UNRELEASED = re.compile(r"^## Unreleased[ \t]*\n", re.M)


class Refused(Exception):
    pass


def version(s):
    m = re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", s)   # no leading zeros
    if not m:
        raise Refused(f"{s!r} is not X.Y.Z")
    return tuple(int(x) for x in m.groups())


def read(path):
    """The file's text with its line endings as they are, so a CR is seen and refused."""
    with open(path, encoding="utf-8", newline="") as fh:
        return fh.read()


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def tag_exists(root, tag):
    git = ["git", "-C", str(root)]
    if subprocess.run(git + ["rev-parse", "-q", "--verify", f"refs/tags/{tag}"],
                      capture_output=True).returncode == 0:
        return True
    if subprocess.run(git + ["remote", "get-url", "origin"], capture_output=True).returncode != 0:
        return False
    r = subprocess.run(git + ["ls-remote", "--tags", "origin", f"refs/tags/{tag}"],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise Refused(f"couldn't ask origin whether {tag} exists: {r.stderr.strip()}")
    return bool(r.stdout.strip())


def prepare(root, ver):
    """{path: new text} for the release, or Refused."""
    want = version(ver)
    log_path = root / "CHANGELOG.md"
    log = read(log_path)
    if "\r" in log:
        raise Refused("CHANGELOG.md has CR line endings; convert it to LF first")
    m = UNRELEASED.search(log)
    if not m:
        raise Refused("CHANGELOG.md has no `## Unreleased` heading")
    nxt = re.compile(r"^## ", re.M).search(log, m.end())
    body_end = nxt.start() if nxt else len(log)
    entries = log[m.end():body_end].strip("\n")
    if not entries.strip():
        raise Refused("`## Unreleased` is empty: nothing to release")
    newest = HEADING.search(log)
    if newest:
        have = tuple(int(x) for x in newest.groups())
        if want <= have:
            raise Refused(f"{ver} isn't greater than the newest release, "
                          f"{'.'.join(map(str, have))}")
    if tag_exists(root, f"v{ver}"):
        raise Refused(f"the tag v{ver} already exists")

    out = {log_path: log[:m.start()] + f"## Unreleased\n\n## {ver}\n\n{entries}\n\n" + log[body_end:]}
    files = sorted((root / "starter" / ".github" / "workflows").glob("*.yml")) + [root / "README.md"]
    for f in files:
        text = read(f)
        if "\r" in text:
            raise Refused(f"{f.relative_to(root)} has CR line endings; convert it to LF first")
        new = PIN.sub(lambda p: f"{p.group(1)}@v{ver}", text)
        if f.name == "README.md":
            new = SUCH_AS.sub(f"such as `@v{ver}`", new)
        if new != text:
            out[f] = new
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("version", help="X.Y.Z")
    ap.add_argument("--root", default=pathlib.Path(__file__).resolve().parent.parent, type=pathlib.Path)
    a = ap.parse_args(argv)
    root = a.root.resolve()
    try:
        changes = prepare(root, a.version)
    except Refused as e:
        print(f"release: refused: {e}. Nothing was changed.", file=sys.stderr)
        return 1
    before = {p: read(p) for p in changes}
    for p, text in changes.items():
        write(p, text)
    check = root / "tests" / "release.sh"
    r = subprocess.run(["bash", str(check), str(root)])
    if r.returncode != 0:
        for p, text in before.items():
            write(p, text)
        print("release: tests/release.sh failed on the result, so every file was put back.", file=sys.stderr)
        return 1
    print(f"release: prepared v{a.version} in {len(changes)} files. Commit them, open the pull "
          f"request and merge it: .github/workflows/release.yml then tags v{a.version}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
