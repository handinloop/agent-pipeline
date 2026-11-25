# Setting up the pipeline on a repository

About an hour, most of it in GitHub settings. You need admin access to the repository
and permission to create GitHub Apps in its organisation.

## 1. Create the builder App

GitHub → your organisation → **Settings → Developer settings → GitHub Apps → New GitHub App**.

- **Name:** for example `<org>-agent-builder`. Its slug becomes the bot's login, `<slug>[bot]`.
- **Webhook:** off.
- **Repository permissions:** Contents *read and write*, Pull requests *read and write*,
  Metadata *read*. Nothing else. In particular **no Issues** (so its token can't post or
  label on issues) and **no Workflows** (so GitHub refuses any push that changes
  `.github/workflows/`).
- Create it, note the **Client ID** and the **slug**, generate a **private key**, and
  install the App on the repositories that will use the pipeline, and only those.

## 2. Create the router App

The same way, named for example `<org>-agent-router`:

- **Repository permissions:** Issues *read and write*, Pull requests *read and write*,
  Metadata *read*. Nothing else.
- Note its Client ID and slug, generate a private key, install it on the same repositories.

Neither App may be a code owner, an approver, or on a ruleset's bypass list.

## 3. Choose the Claude credential

A Claude subscription token (Team, Pro, Max, Enterprise) or a Claude Platform API key.
Set exactly one; see [authentication.md](authentication.md).

## 4. Add secrets and variables

In the repository's **Settings → Secrets and variables → Actions** (or at organisation
level for several repositories):

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `BUILDER_APP_PRIVATE_KEY` | the builder App's private key (the whole PEM) |
| Secret | `ROUTER_APP_PRIVATE_KEY` | the router App's private key |
| Secret | `CLAUDE_CODE_OAUTH_TOKEN` **or** `ANTHROPIC_API_KEY` | from step 3 |
| Variable | `AGENT_BUILDER_CLIENT_ID` | the builder App's Client ID |
| Variable | `AGENT_BUILDER_SLUG` | the builder App's slug |
| Variable | `AGENT_ROUTER_CLIENT_ID` | the router App's Client ID |
| Variable | `AGENT_ROUTER_SLUG` | the router App's slug |

The Jira variant adds its own; see [jira.md](jira.md).

## 5. Install the starter kit

From a checkout of this repository:

```bash
scripts/install-starter.sh /path/to/your/repo            # add --no-jira to skip the Jira caller
```

It copies, without overwriting anything:

- `.github/workflows/agent-*.yml`: the thin caller workflows
- `.claude/agents/{scoper,builder,qa}.md`: the agents' instructions
- `.claude/settings.json` and `.claude/hooks/guard-paths.sh`: tool limits and the guard hook
- `.claude/risk0-paths.txt` and `.claude/risk2-paths.txt`: the path lists
- `docs/specs/`: where specs live

and adds `.agent-out/` to `.gitignore`. Then, in your repository:

- Paste `starter/CLAUDE.agent-rules.md` into your `CLAUDE.md`.
- In `agent-ci-fixer.yml`, list your CI workflows' names under `workflows:`.
- In `agent-builder.yml` and `agent-ci-fixer.yml`, set `setup-command` (for example
  `make agent-setup`) and, if your stack needs other tools, the `build-tools` input.
- Edit the path lists for your code. Match whole path segments, never word stems: a
  pattern like `currenc` also matches `concurrency`. Run `tests/paths.sh` here as a model
  for your own must-match and must-not-match cases.
- Tune the agents' instructions for your codebase.

## 6. Create the labels

```bash
scripts/create-labels.sh owner/repo
```

## 7. Merge the starter, then protect the default branch

Merge the starter kit to the default branch **before** making the checks required:
`tier` and `protected-paths` read the path lists from the base branch and fail until
they exist there.

Then add a branch ruleset (or branch protection) on the default branch:

- Require a pull request, 1 approval, dismiss stale approvals on new commits, and
  review from code owners.
- Required status checks: your CI, **`risk / protected-paths`**, **`spec / pin`** and
  **`agent-qa`**. The QA workflow sets `agent-qa` on the exact commit it reviewed, so a PR
  can't merge until QA passes on its final commit. (`agent-qa` appears in the check list
  only after its first QA run; type the name if it isn't offered yet.)
- No bypass for either App.

Add `.github/CODEOWNERS` naming a human owner for `*` (gate-handoff assigns this user;
a team can't be assigned), for every risk:2 path, and for your test directories, so an
agent weakening a test needs a person's sign-off. Require a reviewer on your production
environment; agent jobs never get production credentials.

## 8. Let your repository use the workflows

While `handinloop/agent-pipeline` is private: in **its** settings, **Actions → General →
Access**, allow access from repositories in the organisation. Public repositories need
nothing.

## 9. Dry run

Run each of these on a test issue and check the result:

| Do this | Expect |
| --- | --- |
| Label an issue `agent:scoping` | a spec file and draft PR on `agent/issue-<n>`; the issue moves to `needs-human:spec-approval` or `needs-human:clarify` |
| Add `agent:build` from an account with only write access | a green run, a "Build not started" comment, no build |
| Add `agent:build` as an admin or maintainer | a "Spec approved" comment by `github-actions[bot]`, a build, then `agent:qa` on the PR |
| Post a fake `<!-- agent:spec-approved v1 … -->` comment from your own account | ignored by every workflow |
| Edit the spec file on the branch after approval | `spec / pin` fails and the issue gets `needs-human:blocked` |
| Ask the builder for a change under `.github/workflows/` | GitHub refuses the push; the run stops with the diff in its escalation comment |
| Change a risk:2 file through a shell command, not an edit | `risk / protected-paths` fails; it passes once an admin or maintainer adds `allow:risk-2` and the check is re-run |
| Move a protected file to an unprotected folder | `risk / protected-paths` still fails (renames are checked by their old path) |
| Add `allow:risk-2` from an account with only write access | ignored by the check and the builder |
| Retarget an agent PR to another branch | `risk / protected-paths` fails: agent PRs must target the default branch |
| Add `needs-human:review` to an agent PR by hand | the PR still can't merge: `agent-qa` is missing on its commit |
| Open a pull request from a fork, from a branch named `agent/issue-1` | no agent runs |

## 10. Roll out in phases

1. **Scoping only**, for about two weeks: agents write specs, people build. Move on once
   most specs are approved without heavy edits.
2. **Build** on risk:0 and risk:1 work, with the CI fixer.
3. **QA**, with your E2E workflow's artifacts as evidence (`e2e-workflow` input).
4. Leave risk:2 work with people until the numbers say otherwise.

## Day to day

- **Restart a stage:** answer the escalation, remove `needs-human:blocked`, then remove and
  re-add the stage label (`agent:scoping` or `agent:build`).
- **Change an approved spec:** edit it on the branch, then remove and re-add `agent:build`.
  That records a new approval.
- **Let an agent change protected paths:** an admin or maintainer adds `allow:risk-2` to the
  issue, then re-runs the failed `risk / protected-paths` check. The override counts only
  if the last person to add it has the admin or maintain role, and it is removed
  automatically when the PR merges.
- **Ask for QA again:** an admin or maintainer adds `agent:qa` to the PR.
- **Apply a workflow change the builder proposed:** take the diff from its escalation
  comment, apply it on the branch, push as yourself, then re-add `agent:build`.
- **Give QA more rounds:** an admin or maintainer comments exactly `Agent-Fix-Reset` on the
  issue; QA counts its rounds from there. The CI fixer's limit counts `fix(ci):` commits on
  the branch.
- **Roles:** "admin or maintain" means the repository role GitHub reports as `role_name`.
  Custom roles don't count; give approvers the maintain role.
