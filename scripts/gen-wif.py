#!/usr/bin/env python3
"""Write the workload-identity-federation copies of the agent workflows (#12).

Each `<name>-wif.yml` is `<name>.yml` with the Claude credential swapped: no
CLAUDE_CODE_OAUTH_TOKEN or ANTHROPIC_API_KEY secret, four federation inputs instead, and
`id-token: write` on the agent job only, for the Anthropic token exchange. A reusable
workflow can't make that permission conditional (GitHub rejects a caller that doesn't
grant what a called job declares, even a skipped one), so federation lives in its own
files, and only callers that choose them grant it.

Never edit a `-wif.yml` file: edit its source, then run this script.

Usage: scripts/gen-wif.py [--check]   (--check fails if a copy is out of date)
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
WF = ROOT / ".github" / "workflows"
SOURCES = ["scoper.yml", "builder.yml", "qa.yml", "ci-fixer.yml", "jira-scoper.yml"]

FED_INPUTS = """\
      anthropic-federation-rule-id:
        description: 'Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console.'
        type: string
        required: true
      anthropic-organization-id:
        description: 'Anthropic organization ID (a UUID) the federation rule belongs to.'
        type: string
        required: true
      anthropic-service-account-id:
        description: 'Anthropic service account ID (svac_…) the agent runs as.'
        type: string
        required: true
      anthropic-workspace-id:
        description: 'Anthropic workspace ID. Optional when the federation rule targets a single workspace.'
        type: string
        default: ""
"""

FED_WITH = """\
          anthropic_federation_rule_id: ${{ inputs.anthropic-federation-rule-id }}
          anthropic_organization_id: ${{ inputs.anthropic-organization-id }}
          anthropic_service_account_id: ${{ inputs.anthropic-service-account-id }}
          anthropic_workspace_id: ${{ inputs.anthropic-workspace-id }}
"""


def once(text, old, new, what, count=1):
    """Replace old with new, insisting it occurs exactly count times: a source that changed
    shape fails here, rather than producing a copy that silently kept a secret."""
    n = text.count(old)
    if n != count:
        sys.exit(f"gen-wif: expected {count} of {what}, found {n}")
    return text.replace(old, new)


def sub_once(text, pattern, new, what, count=1):
    found = len(re.findall(pattern, text, flags=re.M))
    if found != count:
        sys.exit(f"gen-wif: expected {count} of {what}, found {found}")
    return re.sub(pattern, new, text, flags=re.M)


def convert(name, src):
    t = src
    t = sub_once(t, r"^name: ([a-z-]+)$", r"name: \1-wif", "the name: line")
    t = once(t, "  workflow_call:\n    inputs:\n", "  workflow_call:\n    inputs:\n" + FED_INPUTS, "the inputs: block")
    # The two credential secrets, each a three-line declaration.
    t = sub_once(t, r"^      CLAUDE_CODE_OAUTH_TOKEN:\n        description: .*\n        required: false\n", "",
                 "the CLAUDE_CODE_OAUTH_TOKEN secret")
    t = sub_once(t, r"^      ANTHROPIC_API_KEY:\n        description: .*\n        required: false\n", "",
                 "the ANTHROPIC_API_KEY secret")
    # The route's "exactly one credential" check: the inputs are required instead.
    t = sub_once(t, r"^ +HAS_OAUTH: \$\{\{ secrets\.CLAUDE_CODE_OAUTH_TOKEN != '' \}\}\n", "", "HAS_OAUTH")
    t = sub_once(t, r"^ +HAS_KEY: \$\{\{ secrets\.ANTHROPIC_API_KEY != '' \}\}\n", "", "HAS_KEY")
    if name == "jira-scoper.yml":
        t = sub_once(t, r'^( +)if \[ "\$HAS_OAUTH" = "\$HAS_KEY" \]; then\n(?:.*\n)*?\1fi\n', "", "the credential check")
    else:
        # The route still checks the App keys (agent-pipeline#37): only the credential's line goes,
        # and the setup job stays, to say a missing App key, without its credential sentences.
        t = sub_once(t, r'^ +\[ "\$HAS_OAUTH" != "\$HAS_KEY" \] \|\| missing=.*\n', "", "the credential check")
        t = sub_once(t, r'^ +\[ -z "\$cred" \] \|\| echo "::error::Set exactly one of CLAUDE_CODE_OAUTH_TOKEN.*\n', "",
                     "the setup job's credential error")
        t = sub_once(t, r'^ +\[ -z "\$cred" \] \|\| msg\+=" the agent needs exactly one of the Actions secrets.*\n', "",
                     "the setup note's credential sentence")
        t = sub_once(t, r'^ +\[ -z "\$cred" \] \|\| msg\+=" And"\n', "", "the setup note's joining word")
        t = sub_once(t, r"^ +neither\|both\) cred=\$w ;;\n", "", "the setup step's credential words")
        t = sub_once(t, r"(?m)^( +)# SETUP lists what the route found missing: the Claude credential \(neither\|both\), and\n +# builder-key and router-key",
                     r"\1# SETUP lists what the route found missing: builder-key and router-key", "the setup step's comment")
        t = sub_once(t, r"# The Claude credential \(exactly one\) and t", "# T", "the route's comment")
        t = sub_once(t, r"that the Claude credential or an App key is missing", "that an App key is missing",
                     "the setup job's comment")
    # The action's credential.
    t = sub_once(t, r"^          claude_code_oauth_token: \$\{\{ secrets\.CLAUDE_CODE_OAUTH_TOKEN \}\}\n"
                    r"          anthropic_api_key: \$\{\{ secrets\.ANTHROPIC_API_KEY \}\}\n", FED_WITH,
                 "the action's credential inputs")
    # The builder's transcript scrub names both secrets; there are none here.
    if name == "builder.yml":
        t = sub_once(t, r"^          T3: \$\{\{ secrets\.CLAUDE_CODE_OAUTH_TOKEN \}\}\n"
                        r"          T4: \$\{\{ secrets\.ANTHROPIC_API_KEY \}\}\n", "", "the transcript's T3 and T4")
    # id-token: write on the job that runs the agent, and no other.
    head, jobs = t.split("\njobs:\n", 1)
    parts = re.split(r"(?m)^(?=  [a-z][a-z-]*:)", jobs)
    agent = [i for i, p in enumerate(parts) if "anthropics/claude-code-action@" in p]
    if len(agent) != 1:
        sys.exit(f"gen-wif: {name}: expected one job running the agent, found {len(agent)}")
    parts[agent[0]] = once(parts[agent[0]], "    permissions:\n",
                           "    permissions:\n      id-token: write    # the Anthropic federation exchange\n",
                           "the agent job's permissions:")
    t = head + "\njobs:\n" + "".join(parts)
    for leftover in ("CLAUDE_CODE_OAUTH_TOKEN", "ANTHROPIC_API_KEY", "HAS_OAUTH", "HAS_KEY"):
        if leftover in t:
            sys.exit(f"gen-wif: {name}: {leftover} is still in the copy")
    banner = (f"# GENERATED by scripts/gen-wif.py from {name}: don't edit. Edit {name}, then run the\n"
              f"# script. The Claude credential here is workload identity federation (docs/authentication.md).\n")
    return banner + t


def main():
    stale = []
    for name in SOURCES:
        out = WF / name.replace(".yml", "-wif.yml")
        text = convert(name, (WF / name).read_text())
        if "--check" in sys.argv:
            if not out.exists() or out.read_text() != text:
                stale.append(out.name)
        else:
            out.write_text(text)
            print(f"wrote {out.relative_to(ROOT)}")
    if stale:
        sys.exit(f"out of date: {', '.join(stale)}; run scripts/gen-wif.py")
    if "--check" in sys.argv:
        print("the -wif.yml copies are up to date")


if __name__ == "__main__":
    main()
