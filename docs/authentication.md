# Authentication: Claude subscription token or Claude Platform API key

Every agent job calls Claude through
[`anthropics/claude-code-action`](https://github.com/anthropics/claude-code-action). Give
your repository **exactly one** of these Actions secrets. The route job of each workflow
fails with a clear error if neither or both are set.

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

## What the agents can reach with it

The Claude credential is used only by the `claude-code-action` step to call Claude. It
gives no GitHub access: GitHub access comes from the builder App's token (agent jobs that
write code) or a read-only `GITHUB_TOKEN` (QA and the Jira scoper). Treat it as a secret
anyway: an agent step can read its job's environment, which is why the agents' rules
forbid printing environment variables and the publish jobs scan output for secrets.

## Models and cost

Each workflow has a `model` input. The defaults are a larger model for scoping, building
and QA (where judgement matters) and a smaller one for the CI fixer. Lower `max-turns` and
`timeout-minutes` cap each run. See docs/reference.md.
