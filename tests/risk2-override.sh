#!/usr/bin/env bash
# The builder's prompt says the person's risk:2 override is set exactly when the route found
# it. The starter's rules let the agent change a risk:2 path only when its prompt says so,
# and it may not read ALLOW_RISK2, so a prompt that leaves it out stops the build with the
# label on.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import pathlib, re, sys, yaml
root = pathlib.Path(sys.argv[1])
COND = "needs.route.outputs.allow2 == 'true'"
SAYS = "person's override is set"   # the words the starter's rules look for
bad = []

def flat(text):
    return re.sub(r"\s+", " ", re.sub(r"(?m)^\s*#+ ?", "", text))

for rules in ("starter/.claude/agents/builder.md", "starter/CLAUDE.agent-rules.md"):
    if "unless your prompt says the " + SAYS not in flat((root / rules).read_text()):
        bad.append(f"{rules}: no longer says 'unless your prompt says the {SAYS}'")

for name in ("builder.yml", "builder-wif.yml"):
    job = yaml.safe_load((root / ".github/workflows" / name).read_text())["jobs"]["build"]
    steps = [s for s in job["steps"] if s.get("uses", "").startswith("anthropics/claude-code-action@")]
    if len(steps) != 1:
        bad.append(f"{name}: expected one claude-code-action step, found {len(steps)}")
        continue
    prompt = steps[0]["with"]["prompt"]
    # `cond && 'text' || ''`, a quote inside the text doubled, as GitHub's expressions write it.
    pattern = re.compile(r"\$\{\{ " + re.escape(COND) + r" && '((?:[^']|'')+)' \|\| '' \}\}")
    texts = [t.replace("''", "'") for t in pattern.findall(prompt)]
    if len(texts) != 1:
        bad.append(f"{name}: the prompt has {len(texts)} lines on {COND}, not one")
    elif SAYS not in texts[0] or "approved spec" not in texts[0]:
        bad.append(f"{name}: with the override, the prompt doesn't say 'the {SAYS}' and limit it to the approved spec")
    # Without the override the line is empty, and nothing else in the prompt mentions it.
    if re.search(r"override|risk:2|risk-2", pattern.sub("", prompt)):
        bad.append(f"{name}: the prompt mentions the override when it isn't set")
    # The guard hook is let through on the same condition.
    if job["env"].get("ALLOW_RISK2") != "${{ " + COND + " && '1' || '0' }}":
        bad.append(f"{name}: ALLOW_RISK2 isn't set on {COND}")

for b in bad:
    print("FAIL:", b)
if bad:
    sys.exit(1)
print("risk:2 override: all cases pass")
PY
