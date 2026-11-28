#!/usr/bin/env bash
# The agents' --allowedTools: Claude Code scopes file writes with Edit(<path>) rules, which
# cover the Write tool, and a Write(<path>) rule grants nothing. A job that passes
# allowed_bots runs in the default permission mode, where an uncovered write is refused:
# QA's verdict was, on every run on handinloop/books#151. Every agent job sets
# --permission-mode default, so the rules decide whatever allowed_bots is.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
bad = []
for wf in sorted((root / ".github/workflows").glob("*.yml")):
    text = wf.read_text()
    found = re.findall(r"""--allowed-?[Tt]ools[= ]+(?:"([^"]*)"|'([^']*)'|(\S+))""", text)
    rules = [r.strip() for groups in found for r in "".join(groups).split(",") if r.strip()]
    if "anthropics/claude-code-action@" in text:
        if not rules:
            bad.append(f"{wf.name}: runs claude-code-action, but no --allowedTools rule was found")
        # Auto mode (the action's default without allowed_bots) can allow what no rule names.
        if not re.search(r"--permission-mode[= ]+default\b", text):
            bad.append(f"{wf.name}: runs claude-code-action without --permission-mode default")
    for r in rules:
        if re.match(r"(Write|MultiEdit)\(", r):
            bad.append(f"{wf.name}: {r} grants nothing; use Edit({r[r.index('(') + 1:-1]})")
    # Each file a prompt tells the agent to write under ./.agent-out/ is covered by a rule:
    # Edit(<that path>), or a bare Edit or Write.
    broad = {"Edit", "Write"} & set(rules)
    for path in sorted(set(re.findall(r"(\./\.agent-out/[\w.-]+\.md)", text))):
        if not broad and f"Edit({path})" not in rules:
            bad.append(f"{wf.name}: the prompt names {path}, which no --allowedTools rule lets the agent write")
for b in bad:
    print("FAIL:", b)
if bad:
    sys.exit(1)
print("allowed-tools: all cases pass")
PY
