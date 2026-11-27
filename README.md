# agent-pipeline

Reusable GitHub Actions workflows that run Claude Code agents on your issues and pull
requests, with a person at every gate. The agents scope, build, review and fix; people
approve specs, merge and deploy.

> **Status: v0, private preview.** The workflows lint clean and their routing logic is
> tested, but the pipeline has not yet run end to end on a real repository. Dry-run it
> (docs/setup.md, step 9) before you rely on it.

## How it works

```
agent:scoping ──scoper──► needs-human:spec-approval ──PERSON adds agent:build──► builder
                     └──► needs-human:clarify (questions, or too big: split it)      │
                                                                                     ▼
                     PERSON merges ◄── needs-human:review ◄──pass── QA ◄── agent:qa
                                                                      └─changes─► agent:revise ─► builder
                                    any stage that stops ──► needs-human:blocked ──► PERSON
```

The issue's labels are the state machine. Agents only ever move work *into* a
`needs-human:*` state; a person moves it out.

Every agent workflow runs as three jobs: **route → agent → publish**. The route and
publish jobs run no agent code: they check who asked, record approvals, post results and
move labels. The agent job gets only what it needs to do its work. Three identities keep
that separation enforceable:

| Identity | Exists in | Trusted for |
| --- | --- | --- |
| `github-actions[bot]` (the job's `GITHUB_TOKEN`) | route and publish jobs only | the only author routing trusts: spec approvals, QA verdicts, escalations |
| Router GitHub App | route and publish jobs only | labels, so the next workflow starts |
| Builder GitHub App (Contents + Pull requests, no Issues, no Workflows) | agent jobs that write code | nothing |

Details, the threat model and what is left over: [docs/architecture.md](docs/architecture.md).

## What's included

| Workflow | Started by | What it does |
| --- | --- | --- |
| `scoper.yml` | `agent:scoping` on an issue | the agent (read-only, no shell) drafts the spec; the publish job commits it as `docs/specs/issue-<n>.md` on `agent/issue-<n>` with a draft PR, then routes it |
| `builder.yml` | `agent:build` (admin/maintain), or `agent:revise` from the router App | records the approval, builds tests-first, hands to QA or stops |
| `qa.yml` | `agent:qa` on the PR | reviews from the default branch against the approved spec; posts the verdict, sets the required `agent-qa` status, and routes: a pass while `protected-paths` or `spec / pin` fails goes to a person, not back to the builder |
| `ci-fixer.yml` | CI failing on an `agent/issue-*` branch | one fix per run, at most 3 (counted from the router App's labels, not the agent's commits), then a person |
| `risk-tier.yml` | every PR | `risk:0/1/2` and `size:large` labels; the required `protected-paths` check, for agent PRs and any PR the builder App pushed to |
| `spec-pin.yml` | every PR | required check: the spec can't change after approval |
| `gate-handoff.yml` | `needs-human:*` labels, and a schedule | assigns the gate's owner, posts the next step (with the PR's size and protected paths at the merge gate), reminds on stalled items after 48 h |
| `cleanup.yml` | an agent PR merging | removes the `allow:risk-2` override |
| `apply-patch.yml` | `apply-patch` or `merge-main` on an agent PR (admin/maintain) | lands the builder's proposed workflow change, or merges the default branch in, with a separate pusher App (optional) |
| `jira-scoper.yml` | Jira Automation (`repository_dispatch`) | the Jira variant of scoping ([docs/jira.md](docs/jira.md)) |

`starter/` holds what goes into your repository: the caller workflows, the agents'
instructions (`.claude/agents/`), the guard hook, path lists, labels and a `CLAUDE.md` block.

## Quick start

1. Create two GitHub Apps (builder and router) and install them on your repository.
2. Choose how to pay for Claude: a **Claude Team (or Pro/Max/Enterprise) subscription
   token** or a **Claude Platform API key**. See [docs/authentication.md](docs/authentication.md).
3. Copy the starter kit: `scripts/install-starter.sh /path/to/your/repo`.
4. Create the labels: `scripts/create-labels.sh owner/repo`.
5. Add the secrets and variables, turn on branch protection, and dry-run.

The full walkthrough is [docs/setup.md](docs/setup.md); every input is listed in
[docs/reference.md](docs/reference.md).

## Using it from your repository

Your caller workflows reference this repository by tag:

```yaml
jobs:
  builder:
    uses: handinloop/agent-pipeline/.github/workflows/builder.yml@v0.3.0
    with:
      builder-app-client-id: ${{ vars.AGENT_BUILDER_CLIENT_ID }}
      # …
    secrets: inherit
```

Callers pin a release tag, such as `@v0.3.0`; there is no moving `@v0` tag. Read the
[CHANGELOG](CHANGELOG.md) before you move to a new release: some need caller changes.
For the strongest pinning, use the release's commit SHA instead.
While this repository is private, its **Settings → Actions → General → Access** must allow
repositories in the organisation.

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities privately as
[SECURITY.md](SECURITY.md) describes, not in public issues.

## License

[Apache-2.0](LICENSE).
