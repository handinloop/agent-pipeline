#!/usr/bin/env bash
# The runs-on input moves the agent job alone (docs/setup.md step 10): in every workflow
# that takes it, exactly one job reads it, that job is the one that runs the agent, and it
# holds no router or pusher key. Every other job stays on GitHub's hosted runners.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import pathlib, re, sys
import yaml

root = pathlib.Path(sys.argv[1])
fail = []
takers = 0
for path in sorted((root / ".github/workflows").glob("*.yml")):
    doc = yaml.safe_load(path.read_text())
    call = ((doc.get(True) or doc.get("on") or {}) or {})
    call = call.get("workflow_call") if isinstance(call, dict) else None
    inputs = (call or {}).get("inputs") or {}
    jobs = doc.get("jobs") or {}
    readers = [n for n, j in jobs.items() if "inputs.runs-on" in str(j.get("runs-on", ""))]
    if "runs-on" not in inputs:
        if readers:
            fail.append(f"{path.name}: jobs {readers} read inputs.runs-on, which it doesn't declare")
        continue
    takers += 1
    desc = inputs["runs-on"].get("description", "")
    if "docs/setup.md step 10" not in desc:
        fail.append(f"{path.name}: the runs-on input's description doesn't point at docs/setup.md step 10")
    agent = [n for n, j in jobs.items()
             if any("anthropics/claude-code-action@" in str(s.get("uses", "")) for s in j.get("steps", []))]
    if readers != agent or len(agent) != 1:
        fail.append(f"{path.name}: inputs.runs-on is read by {readers}, want exactly the agent job {agent}")
    for n, j in jobs.items():
        text = yaml.safe_dump(j)
        if n in readers:
            # Holding a key is reading its value; `secrets.X != ''` only asks whether it is set.
            for key in re.findall(r"secrets\.(ROUTER_APP_PRIVATE_KEY|AGENT_PUSHER_PRIVATE_KEY)\s*\}\}", text):
                fail.append(f"{path.name}: job {n} runs on the caller's runner and holds {key}")
            if str(j.get("runs-on")) != "${{ fromJSON(inputs.runs-on) }}":
                fail.append(f"{path.name}: job {n} runs-on is {j.get('runs-on')!r}, want the input as JSON")
        elif j.get("runs-on") != "ubuntu-latest":
            fail.append(f"{path.name}: job {n} runs on {j.get('runs-on')!r}, want ubuntu-latest")

if takers < 10:
    fail.append(f"only {takers} workflows take runs-on, want the 10 agent workflows")
setup = (root / "docs/setup.md").read_text()
if "\n## 10. Optional: run the agent jobs on a runner pool of your own\n" not in setup:
    fail.append("docs/setup.md has no step 10 for a runner pool")
for want in ("one job", "ephemeral", "nothing else", "privileged", "timeout-minutes", "permissions"):
    if want not in setup.split("## 10.", 1)[-1].split("\n## Day to day", 1)[0]:
        fail.append(f"docs/setup.md step 10 doesn't mention {want!r}")
if fail:
    print("\n".join(fail)); sys.exit(1)
print(f"runs-on: ok ({takers} workflows)")
PY
