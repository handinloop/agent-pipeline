#!/usr/bin/env bash
# The workload-identity-federation copies (#12): generated, the credential swapped, and
# id-token: write on the agent job only, in the copies only.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$root/scripts/gen-wif.py" --check > /dev/null
python3 - "$root/.github/workflows" <<'PY'
import pathlib, sys
import yaml

wf = pathlib.Path(sys.argv[1])
fail = []
def jobs(doc):
    return doc.get("jobs") or {}
def runs_agent(job):
    return any("anthropics/claude-code-action@" in str(s.get("uses", "")) for s in job.get("steps", []))
def id_token(job):
    return (job.get("permissions") or {}).get("id-token")

for src in ["scoper", "builder", "qa", "ci-fixer", "jira-scoper"]:
    orig = yaml.safe_load((wf / f"{src}.yml").read_text())
    copy = yaml.safe_load((wf / f"{src}-wif.yml").read_text())
    call = (copy.get(True) or copy.get("on"))["workflow_call"]
    for name, job in jobs(orig).items():
        if id_token(job):
            fail.append(f"{src}.yml: job {name} holds id-token; only the -wif copy may")
    agent = [n for n, j in jobs(copy).items() if runs_agent(j)]
    if len(agent) != 1:
        fail.append(f"{src}-wif.yml: {len(agent)} jobs run the agent, want 1")
    for name, job in jobs(copy).items():
        want = "write" if name in agent else None
        if id_token(job) != want:
            fail.append(f"{src}-wif.yml: job {name} id-token is {id_token(job)!r}, want {want!r}")
    secrets = call.get("secrets") or {}
    for s in ("CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY"):
        if s in secrets:
            fail.append(f"{src}-wif.yml declares the secret {s}")
    inputs = call.get("inputs") or {}
    for i in ("anthropic-federation-rule-id", "anthropic-organization-id", "anthropic-service-account-id"):
        if not (inputs.get(i) or {}).get("required"):
            fail.append(f"{src}-wif.yml: input {i} isn't required")
    for name in agent:
        step = [s for s in jobs(copy)[name]["steps"] if "anthropics/claude-code-action@" in str(s.get("uses", ""))][0]
        w = step.get("with") or {}
        for k in ("federation-rule-id", "organization-id", "service-account-id", "workspace-id"):
            key, want = "anthropic_" + k.replace("-", "_"), "${{ inputs.anthropic-" + k + " }}"
            if w.get(key) != want:
                fail.append(f"{src}-wif.yml: the action's {key} is {w.get(key)!r}, want {want!r}")
        for k in ("anthropic_api_key", "claude_code_oauth_token"):
            if k in w:
                fail.append(f"{src}-wif.yml: the action still gets {k}")
    # setup says a missing App key (agent-pipeline#37) as well as a missing secret credential, so a
    # copy keeps it; the Jira scoper has none.
    if set(jobs(copy)) != set(jobs(orig)):
        fail.append(f"{src}-wif.yml: its jobs differ from {src}.yml's")
    if src != "jira-scoper" and "App private key" not in (wf / f"{src}-wif.yml").read_text():
        fail.append(f"{src}-wif.yml: its setup note doesn't say a missing App key")
for f in fail:
    print("FAIL:", f)
sys.exit(1 if fail else 0)
PY
echo "wif copies: all cases pass"
