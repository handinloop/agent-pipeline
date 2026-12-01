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

## 2b. Optional: create the pusher App

Only needed for the `apply-patch` and `merge-main` labels, which push what the builder
App can't: a workflow change the builder proposed, or a merge of the default branch that
brings in one. Without it, a person does those pushes by hand.

- **Name:** for example `<org>-agent-pusher`.
- **Repository permissions:** Contents *read and write*, Workflows *read and write*,
  Metadata *read*. Nothing else.
- Note its Client ID, generate a private key, install it on the same repositories.
- In the repository's **Settings → Environments**, create an environment named
  `agent-push`. Under **Deployment branches and tags**, allow the default branch only.
  Add the private key there as the environment secret `AGENT_PUSHER_PRIVATE_KEY`, not as
  a repository or organisation secret, so only the apply-patch job can read it.

Neither App may be a code owner, an approver, or on a ruleset's bypass list.

## 3. Choose the Claude credential

Workload identity federation (no secret: the `-wif.yml` workflows, with `id-token: write`
granted), or exactly one stored secret, a Claude Platform API key or a subscription token
(Team, Pro, Max, Enterprise). See [authentication.md](authentication.md).

## 4. Add secrets and variables

In the repository's **Settings → Secrets and variables → Actions** (or at organisation
level for several repositories):

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `BUILDER_APP_PRIVATE_KEY` | the builder App's private key (the whole PEM) |
| Secret | `ROUTER_APP_PRIVATE_KEY` | the router App's private key |
| Secret | `CLAUDE_CODE_OAUTH_TOKEN` **or** `ANTHROPIC_API_KEY` | from step 3 (not with federation) |
| Variable | `ANTHROPIC_FEDERATION_RULE_ID`, `ANTHROPIC_ORGANIZATION_ID`, `ANTHROPIC_SERVICE_ACCOUNT_ID`, `ANTHROPIC_WORKSPACE_ID` | with federation instead of a secret (step 3) |
| Variable | `AGENT_BUILDER_CLIENT_ID` | the builder App's Client ID |
| Variable | `AGENT_BUILDER_SLUG` | the builder App's slug |
| Variable | `AGENT_ROUTER_CLIENT_ID` | the router App's Client ID |
| Variable | `AGENT_ROUTER_SLUG` | the router App's slug |
| Variable | `AGENT_PUSHER_CLIENT_ID` | the pusher App's Client ID (optional, step 2b) |
| Environment secret | `AGENT_PUSHER_PRIVATE_KEY` | in the `agent-push` environment only (optional, step 2b) |

The Jira variant adds its own; see [jira.md](jira.md).

## 5. Install the starter kit

From a checkout of this repository:

```bash
scripts/install-starter.sh /path/to/your/repo            # add --no-jira to skip the Jira caller
```

It copies, without overwriting anything:

- `.github/workflows/agent-*.yml`: the thin caller workflows (delete `agent-apply-patch.yml`
  if you skip step 2b, and `agent-ci-required.yml` if your CI isn't path-filtered)
- `.claude/agents/{scoper,builder,qa}.md`: the agents' instructions
- `.claude/settings.json` and `.claude/hooks/guard-paths.sh`: tool limits and the guard hook
- `.claude/risk0-paths.txt` and `.claude/risk2-paths.txt`: the path lists
- `docs/specs/`: where specs live

and adds `.agent-out/` to `.gitignore`. Then, in your repository:

- Paste `starter/CLAUDE.agent-rules.md` into your `CLAUDE.md`.
- With federation (step 3), switch the four agent callers (`agent-scoper.yml`,
  `agent-builder.yml`, `agent-qa.yml`, `agent-ci-fixer.yml`) to the `-wif.yml` workflows as
  `docs/authentication.md`, Option 3, shows.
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
  **`agent-qa`**. If your CI is path-filtered, its checks can't be required by name (a PR
  that doesn't touch a workflow's paths never gets its check): require **`ci-required`**
  instead, set by `agent-ci-required.yml` from every run of the CI workflows you list
  there, and make sure every PR starts at least one of them. The QA workflow sets `agent-qa` on the exact commit it reviewed, so a PR
  can't merge until QA passes on its final commit. (`agent-qa` appears in the check list
  only after its first QA run; type the name if it isn't offered yet.)
- No bypass for either App.

Add `.github/CODEOWNERS` naming a human owner for `*` (gate-handoff assigns this user;
a team can't be assigned), for every risk:2 path, and for your test directories, so an
agent weakening a test needs a person's sign-off. Require a reviewer on your production
environment; agent jobs never get production credentials.

## 8. Dry run

Run each of these on a test issue and check the result:

| Do this | Expect |
| --- | --- |
| Label an issue `agent:scoping` | a spec file and draft PR on `agent/issue-<n>`; the issue moves to `needs-human:spec-approval` or `needs-human:clarify` |
| Label an issue `agent:scoping` before the Claude credential is set (or with both secrets set) | a red run and one "Not started" comment on the issue naming the secrets; re-run all its jobs once one is set |
| Label an issue `agent:scoping` with `BUILDER_APP_PRIVATE_KEY` or `ROUTER_APP_PRIVATE_KEY` not available to the repository (an organization secret that doesn't include it, say) | a red run and one "Not started" comment on the issue naming the missing key, and how to get a new one (the App's settings, Private keys: an Actions secret can't be read back); re-run all its jobs once it's set. The builder, QA and the CI fixer say the same for the keys they use |
| Run a stage with the router App's client ID or key wrong, or the App not installed | a red run and one "Not done" comment on the issue or PR naming `router-app-client-id`, `ROUTER_APP_PRIVATE_KEY` and the installation; re-run all its jobs once fixed |
| Add `agent:build` from an account with only write access | a green run, a "Build not started" comment, no build |
| Add `agent:build` as an admin or maintainer | a "Spec approved" comment by `github-actions[bot]`, a build, then `agent:qa` on the PR |
| Post a fake `<!-- agent:spec-approved v1 … -->` comment from your own account | ignored by every workflow |
| Edit the spec file on the branch after approval | `spec / pin` fails and the issue gets `needs-human:blocked` |
| Ask the builder for a change under `.github/workflows/` | GitHub refuses the push; the run stops with the diff in its escalation comment |
| Change a risk:2 file through a shell command, not an edit | `risk / protected-paths` fails; it passes once an admin or maintainer adds `allow:risk-2` and the check is re-run |
| Have the builder push a risk:2 change to a person's open PR branch | `risk / protected-paths` fails on that PR until an admin or maintainer adds `allow:risk-2` to the PR |
| Let CI fail on an agent PR until the fixer stops | after `max-attempts` `agent:ci-fix` labels on the issue, the PR is `needs-human:blocked`, whatever the fixer's commits were called |
| Let QA pass on an agent PR whose `risk / protected-paths` is failing | `needs-human:blocked` with a comment naming the check, not `agent:revise` |
| Move a protected file to an unprotected folder | `risk / protected-paths` still fails (renames are checked by their old path) |
| Add `allow:risk-2` from an account with only write access | ignored by the check and the builder |
| Retarget an agent PR to another branch | `risk / protected-paths` fails: agent PRs must target the default branch |
| Add `needs-human:review` to an agent PR by hand | the PR still can't merge: `agent-qa` is missing on its commit; from an account without admin or maintain, the label is removed with a "Not a merge gate" comment |
| QA passes on an agent PR | the merge handoff states the PR's size and the protected paths it changes |
| Ask the builder for a workflow change, then add `apply-patch` to its PR as an admin or maintainer | the diff from the "Workflow changes for a person to push" comment is pushed by the pusher App, with a "Applied" comment; from a write-role account, a "Not done" comment and no push |
| Add `merge-main` to an agent PR that is behind the default branch | the default branch is merged into the branch, with a `Merged-Main` trailer; on a conflict, or an actionlint finding in a workflow that differs from the default branch's, a "Not done" comment saying which |
| Open a pull request from a fork, from a branch named `agent/issue-1` | no agent runs |

## 9. Roll out in phases

1. **Scoping only**, for about two weeks: agents write specs, people build. Move on once
   most specs are approved without heavy edits.
2. **Build** on risk:0 and risk:1 work, with the CI fixer.
3. **QA**, with your E2E workflow's artifacts as evidence (`e2e-workflow` input). QA waits
   up to `e2e-wait-minutes` (default 10) for that workflow's run for the reviewed commit.
   The wait comes out of the QA job's `timeout-minutes` and is capped to leave the agent
   20 of them, so raise `timeout-minutes` by `e2e-wait-minutes` (40 for the defaults).
   QA reads `e2e/RUN.md` to know which run its evidence is from, or why there is none.
4. Leave risk:2 work with people until the numbers say otherwise.

## Day to day

- **Restart a stage:** answer the escalation. For a build, remove and re-add `agent:build`
  with `needs-human:blocked` still on: the approval removes it, and while the PR is already
  at QA, a revise round or the merge gate, a build without it is refused as "already
  built". For scoping, remove `needs-human:blocked`, then remove and re-add `agent:scoping`.
- **Change an approved spec:** edit it on the branch, then remove and re-add `agent:build`.
  That records a new approval.
- **Let an agent change protected paths:** an admin or maintainer adds `allow:risk-2` to the
  issue, then re-runs the failed `risk / protected-paths` check. The override counts only
  if the last person to add it has the admin or maintain role, and it is removed
  automatically when the PR merges.
- **Ask for QA again:** an admin or maintainer adds `agent:qa` to the PR.
- **QA passed but `protected-paths` or `spec / pin` failed:** the PR is
  `needs-human:blocked`, and QA's comment names each failing check. For
  `risk / protected-paths`, add `allow:risk-2` to the issue if the change is intended and
  re-run the check; for `spec / pin`, read the spec and approve it again (remove and re-add
  `agent:build`). Then remove `needs-human:blocked` and add `agent:qa`: QA reads the checks
  again, leaving out its own earlier `agent-qa` result. These don't go back to the builder,
  which has nothing to fix. Other failing checks still go to `agent:revise` and the CI fixer.
- **Apply a workflow change the builder proposed:** read the diff in the "Workflow changes
  for a person to push" comment on the PR. To land it, add `apply-patch` to the PR (admin
  or maintain role); it applies exactly that diff, lints it with actionlint and pushes it,
  or says why not. Add `allow:risk-2` to the issue (workflows are protected paths), then
  re-add `agent:build`. Without the pusher App, apply the diff on the branch by hand and
  push as yourself. If a diff's fence looks cut short where it renders, a line of the diff
  closed it: ask for a new build rather than landing a partial patch.
- **The builder can't merge the default branch** (GitHub refuses its push because the
  default branch changed a workflow): add `merge-main` to the PR. It merges, lints the
  merged workflows that differ from the default branch's, and pushes a commit with a
  `Merged-Main` trailer; or it names the conflicted files, which you then merge by hand.
  Then restart the stage.
- **A stalled item:** the scheduled gate-handoff run reminds on items waiting on a person,
  on a stage label still there after `stall-hours` (its run likely died: a lost runner or
  a cancelled run), and on an agent PR that neither it nor its issue carries a pipeline
  label on. Each reminder names the label that moves it on.
- **A run that lost its runner or hit its time limit:** the stop comment says so, quoting
  GitHub's annotation; a lost runner keeps no log. Work pushed so far is on the branch:
  restart the stage, or raise `timeout-minutes` (or use hosted runners for agent jobs if
  your self-hosted pool is reclaimed often).
- **Give QA more rounds:** an admin or maintainer comments exactly `Agent-Fix-Reset` on the
  issue; QA counts its rounds from there, and the CI fixer its attempts. The CI fixer's
  attempts are the router App's `agent:ci-fix` labels on the issue, one per attempt (each
  starts other workflows that do nothing, as any label does); `max-attempts` caps them.
- **Roles:** "admin or maintain" means the repository role GitHub reports as `role_name`.
  Custom roles don't count; give approvers the maintain role.
