# Authentication: workload identity federation, an API key, or a subscription token

Every agent job calls Claude through
[`anthropics/claude-code-action`](https://github.com/anthropics/claude-code-action). There
are three ways to give it a credential:

- **Workload identity federation** (Option 3): no Claude secret stored at all. The agent
  job exchanges GitHub's OIDC token for a short-lived Claude token. Use the `-wif.yml`
  workflows. Prefer it for an organisation.
- **A Claude Platform API key** (Option 2), or **a subscription token** (Option 1), stored
  as an Actions secret. Use the ordinary workflows, and give your repository **exactly
  one** of these secrets. If neither or both are set, a workflow started by a label or a
  failed CI run posts a "Not started" note on the issue or pull request saying so, and
  fails.

| Secret | What it is | Usage is billed to |
| --- | --- | --- |
| `CLAUDE_CODE_OAUTH_TOKEN` | A long-lived token from `claude setup-token`, available on Pro, Max, Team and Enterprise plans | the subscription seat that generated it |
| `ANTHROPIC_API_KEY` | A key from the [Claude Console](https://platform.claude.com) | the Console workspace the key belongs to |

Your caller workflows pass secrets with `secrets: inherit`, so the names above must match
exactly. The pipeline's other secrets are the two Apps' private keys, and the Jira ones if
you use the Jira variant (docs/setup.md).

## Option 1: a Claude Team subscription token

Choose this when your team already pays for Claude Team seats and you want agent runs
to come out of that subscription rather than separate API billing.

1. **Choose whose seat pays.** The token is tied to the seat that generated it, so
   every agent run uses that seat's usage limits. A token from a person's own seat
   spends their limits; a dedicated seat (for example `agents@<company>`) keeps the
   pipeline's usage apart. Check Anthropic's terms for your plan before using a seat
   for automation.
2. **Team admin settings.** Make sure Claude Code is enabled for that seat. If runs
   should continue once the seat reaches its limit, turn on extra usage in the admin
   settings; otherwise runs are rejected until the limit resets.
3. **Create the token.** Signed in as that seat, run:

   ```bash
   claude setup-token
   ```

   Store the result as the repository (or organisation) Actions secret
   `CLAUDE_CODE_OAUTH_TOKEN`. Note when it expires and rotate it before then.
4. **Fit the pipeline to one seat.** Keep agent concurrency low (the starter workflows
   already serialise per issue and per branch), keep `max-turns` tight, use a smaller
   model for the CI fixer (its default), and review the seat's usage each week.

Anthropic's GitHub Actions documentation recommends an API key rather than a
subscription token for a secret shared across an organisation, because the token
belongs to one person's subscription. If many repositories will share one secret,
consider option 2.

## Option 2: a Claude Platform API key

Choose this for organisation-wide use, separate billing, or per-repository spend limits.

1. In the [Claude Console](https://platform.claude.com), create a workspace for the
   pipeline and set its spend limit.
2. Create an API key in that workspace. One key per repository makes spend easy to
   attribute.
3. Store it as the Actions secret `ANTHROPIC_API_KEY`.
4. Rotate it on a schedule, and delete it in the Console when you retire it (deleting
   the GitHub secret alone leaves the key valid).

## Option 3: workload identity federation (keyless)

The agent job asks GitHub for an OIDC token and exchanges it with Anthropic for a
short-lived one; nothing Claude-related is stored in GitHub. The federation copies of the
agent workflows, `scoper-wif.yml`, `builder-wif.yml`, `qa-wif.yml`, `ci-fixer-wif.yml` and
`jira-scoper-wif.yml`, are generated from the ordinary ones (`scripts/gen-wif.py`) and
differ only in the credential. Each declares `id-token: write` on its agent job, so a
caller of one must grant it.

1. In the [Claude Console](https://platform.claude.com), create a workspace for the pipeline
   (with its spend limit) and a service account in it.
2. Add a federation rule for GitHub's issuer `https://token.actions.githubusercontent.com`,
   audience `https://api.anthropic.com`, and a subject prefix for your repository. With
   GitHub's default OIDC subject template that is `repo:<owner>/<repo>:`. If the repository
   or organisation customised the template, the subject is whatever its claim keys make:
   with immutable subjects the repository part reads `repo:<owner>@<owner-id>/<repo>@<repo-id>`,
   and if `repo` isn't the first claim key no `repo:` prefix matches at all. Keep `repo`
   first, and read the subject GitHub actually presented from a run before trusting a
   prefix. The prefix must cover both subjects the agent jobs present:
   `…:ref:refs/heads/<default branch>` (issue, `workflow_run` and `repository_dispatch`
   events: the scoper, builder, CI fixer and Jira scoper) and `…:pull_request` (QA, and a
   revise round).
3. Store the rule, organisation, service account and (if it has several) workspace IDs as
   repository variables, for example `ANTHROPIC_FEDERATION_RULE_ID`,
   `ANTHROPIC_ORGANIZATION_ID`, `ANTHROPIC_SERVICE_ACCOUNT_ID`, `ANTHROPIC_WORKSPACE_ID`.
   They are identifiers, not secrets.
4. In each agent caller, point `uses:` at the `-wif.yml` copy, grant `id-token: write`, and
   pass the four inputs. For `agent-builder.yml`:

   ```yaml
   permissions:
     contents: read
     issues: write
     pull-requests: write
     actions: read
     checks: read
     id-token: write                # the Anthropic federation exchange
   jobs:
     builder:
       if: github.event.label.name == 'agent:build' || github.event.label.name == 'agent:revise'
       uses: handinloop/agent-pipeline/.github/workflows/builder-wif.yml@<release>
       with:
         builder-app-client-id: ${{ vars.AGENT_BUILDER_CLIENT_ID }}
         builder-app-slug: ${{ vars.AGENT_BUILDER_SLUG }}
         router-app-client-id: ${{ vars.AGENT_ROUTER_CLIENT_ID }}
         router-app-slug: ${{ vars.AGENT_ROUTER_SLUG }}
         anthropic-federation-rule-id: ${{ vars.ANTHROPIC_FEDERATION_RULE_ID }}
         anthropic-organization-id: ${{ vars.ANTHROPIC_ORGANIZATION_ID }}
         anthropic-service-account-id: ${{ vars.ANTHROPIC_SERVICE_ACCOUNT_ID }}
         anthropic-workspace-id: ${{ vars.ANTHROPIC_WORKSPACE_ID }}
       secrets: inherit
   ```

   Do the same for `agent-scoper.yml`, `agent-qa.yml` and `agent-ci-fixer.yml` (and
   `agent-jira.yml`). The other callers don't run an agent and need no change.
5. Delete the `ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN` secret, and revoke the key or
   token itself.
6. Dry run one stage (label an issue `agent:scoping`). A refused exchange fails the agent
   step with Anthropic's reason; if the subject GitHub presented isn't covered by the
   rule's prefix, the rule is what to change.

**What `id-token: write` adds.** Any code the agent job runs can mint a GitHub OIDC token
for the repository: the agent's own commands, and the builder's and CI fixer's
`setup-command`, which runs the agent's branch before the agent starts. That token is worth
whatever trusts it: your Anthropic rule, and any cloud role (AWS, GCP, Azure) whose trust
policy matches the subject it carries.

**A role trusted by repository and branch is within the agents' reach.** The scoper,
builder, CI fixer and Jira scoper present `repo:<owner>/<repo>:ref:refs/heads/<default
branch>`, the same subject a typical deploy role trusts. Before switching on, check every
cloud role that trusts this repository:

- trust a deploy role by **environment** (`repo:<owner>/<repo>:environment:<name>`, with the
  environment limited to its branch and reviewers): agent jobs declare no environment, so
  they can't present that subject; or
- with a customised subject template that keeps `repo` first and adds `job_workflow_ref`,
  trust exactly the workflow file that deploys, which no agent workflow is;
- never trust `repo:<owner>/<repo>:*` or `…:ref:refs/heads/<branch>` alone.

If a role can't be changed, don't use federation in that repository: a stored API key
(Option 2) gives agent jobs no OIDC token.

## What the agents can reach with it

The Claude credential (a stored secret, or with Option 3 a short-lived token) is used only
by the `claude-code-action` step to call Claude. It gives no GitHub access: GitHub access comes from the builder App's token (agent jobs that
write code) or a read-only `GITHUB_TOKEN` (QA and the Jira scoper). Treat it as a secret
anyway: an agent step can read its job's environment, which is why the agents' rules
forbid printing environment variables and the publish jobs scan output for secrets.

## Models and cost

Each workflow has a `model` input. The defaults are a larger model for scoping, building
and QA (where judgement matters) and a smaller one for the CI fixer. **The defaults move
with releases**: a release may point them at newer models, and the CHANGELOG says when.
To keep one model across upgrades, set `model` in your callers. Lower `max-turns` and
`timeout-minutes` cap each run. See docs/reference.md.
