#!/usr/bin/env bash
# The runs-on input moves the agent job alone (docs/setup.md step 10). In every workflow
# that takes it:
# - exactly one job reads it, the job that runs the agent; every other job is on
#   GitHub's hosted runner;
# - in its expressions, that job reads only the secrets step 10 says reach a pool: the
#   Claude credential, its GITHUB_TOKEN, and the builder App's key in build and fix.
#   Asking whether a secret is set sends it to the runner too, so that counts as a read;
# - the outputs it reads from other (hosted) jobs come from steps that read no secret's
#   value (checking that one is set is fine there) and mint no token;
# - no workflow-level env reads a secret.
# A step can still hand a secret on in ways no file shows (an artifact, a file a run:
# script writes): this checks the forms a workflow declares, and review does the rest.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import pathlib, re, sys
import yaml

root = pathlib.Path(sys.argv[1])
fail = []
POOL_SECRETS = {"claude_code_oauth_token", "anthropic_api_key", "github_token"}
BUILDER_KEY_JOBS = {"builder.yml": "build", "ci-fixer.yml": "fix"}
RUNS_ON = r"inputs\s*(?:\.\s*runs-on\b|\[\s*['\"]runs-on['\"]\s*\])"

def expressions(node):
    """Every ${{ }} expression in a parsed YAML node, lower-cased (contexts ignore case)."""
    return [e.lower() for e in re.findall(r"\$\{\{(.*?)\}\}", yaml.safe_dump(node), re.S)]

def secret_reads(node, allowed, presence_ok=False):
    """The secrets node's expressions read, beyond allowed. With presence_ok, a check of
    whether a secret is set (`secrets.X != ''`) doesn't count: on GitHub's runner the step
    sees only true or false. On the caller's runner it counts, as the runner gets the value."""
    bad = []
    for e in expressions(node):
        if presence_ok:
            e = re.sub(r"\bsecrets\s*\.\s*[a-z0-9_]+\s*[!=]=\s*''", "", e)
        for m in re.finditer(r"\bsecrets\b(?:\s*\.\s*([a-z0-9_]+))?", e):
            if m.group(1) not in allowed:
                bad.append(f"secrets.{m.group(1)}" if m.group(1) else f"secrets in {e.strip()[:40]!r}")
    return bad

def output_sources(jobs, job, output):
    """The steps of jobs[job] that its output is made from."""
    j = jobs.get(job) or {}
    value = str((j.get("outputs") or {}).get(output, ""))
    ids = set(re.findall(r"steps\.([\w-]+)\.outputs", value.lower()))
    return value, [s for s in j.get("steps", []) if str(s.get("id", "")).lower() in ids]

takers = 0
for path in sorted((root / ".github/workflows").glob("*.yml")):
    doc = yaml.safe_load(path.read_text())
    call = doc.get(True) or doc.get("on") or {}
    call = call.get("workflow_call") if isinstance(call, dict) else None
    inputs = (call or {}).get("inputs") or {}
    jobs = doc.get("jobs") or {}
    readers = [n for n, j in jobs.items() if re.search(RUNS_ON, str(j.get("runs-on", "")), re.I)]
    if "runs-on" not in inputs:
        if readers:
            fail.append(f"{path.name}: jobs {readers} read inputs.runs-on, which it doesn't declare")
        continue
    takers += 1
    for bad in secret_reads(doc.get("env") or {}, set()):
        fail.append(f"{path.name}: the workflow-level env reads {bad}, which reaches every job")
    desc = inputs["runs-on"].get("description", "")
    if "docs/setup.md step 10" not in desc:
        fail.append(f"{path.name}: the runs-on input's description doesn't point at docs/setup.md step 10")
    agent = [n for n, j in jobs.items()
             if any("anthropics/claude-code-action@" in str(s.get("uses", "")) for s in j.get("steps", []))]
    if readers != agent or len(agent) != 1:
        fail.append(f"{path.name}: inputs.runs-on is read by {readers}, want exactly the agent job {agent}")
    for n, j in jobs.items():
        if n not in readers:
            if j.get("runs-on") != "ubuntu-latest":
                fail.append(f"{path.name}: job {n} runs on {j.get('runs-on')!r}, want ubuntu-latest")
            continue
        if not re.fullmatch(r"\$\{\{\s*fromjson\(\s*" + RUNS_ON + r"\s*\)\s*\}\}", str(j.get("runs-on")), re.I):
            fail.append(f"{path.name}: job {n} runs-on is {j.get('runs-on')!r}, want the input as JSON")
        allowed = POOL_SECRETS | ({"builder_app_private_key"}
                                  if BUILDER_KEY_JOBS.get(path.name.replace("-wif", "")) == n else set())
        for bad in secret_reads(j, allowed):
            fail.append(f"{path.name}: job {n} runs on the caller's runner and reads {bad}")
        for e in expressions(j):
            for src, out in re.findall(r"needs\s*\.\s*([\w-]+)\s*\.\s*outputs\s*\.\s*([\w-]+)", e):
                value, steps = output_sources(jobs, src, out)
                if secret_reads({"v": value}, set()):
                    fail.append(f"{path.name}: job {n} reads {src}'s output {out}, which is a secret")
                for s in steps:
                    if secret_reads(s, set(), presence_ok=True) or "create-github-app-token@" in str(s.get("uses", "")):
                        fail.append(f"{path.name}: job {n} reads {src}'s output {out}, made by a step "
                                    f"that holds a secret or mints a token ({s.get('id')})")

if takers < 10:
    fail.append(f"only {takers} workflows take runs-on, want the 10 agent workflows")
setup = (root / "docs/setup.md").read_text()
if "\n## 10. Optional: run the agent jobs on a runner pool of your own\n" not in setup:
    fail.append("docs/setup.md has no step 10 for a runner pool")
step10 = setup.split("\n## 10.", 1)[-1].split("\n## Day to day", 1)[0]
for want in ("### What reaches the pool", "### What a pool must give you",
             "### The runner's own credentials", "builder App's private key",
             "The router and pusher Apps' keys never reach it", "ephemeral",
             "GitHub App connection", "`id-token: write`", "timeout-minutes"):
    if want not in step10:
        fail.append(f"docs/setup.md step 10 doesn't say {want!r}")
if fail:
    print("\n".join(fail)); sys.exit(1)
print(f"runs-on: ok ({takers} workflows)")
PY
