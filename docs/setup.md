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
| Add `merge-main` to an agent PR that is behind the default branch | the default branch is merged into the branch, with a `Merged-Main` trailer; on a conflict, or an actionlint finding in a workflow that differs from the default branch's, a "Not done" comment saying which (for a conflict, pointing at `resolve-conflict` unless the default branch's side changes a workflow) |
| Add `resolve-conflict` to an agent PR that conflicts with the default branch, as an admin or maintainer | the label comes off, the builder merges the default branch and resolves the conflicts, and a "Merged" comment says how to hand it to QA (naming each label on the PR or issue to take off first; it moves none); from a write-role account or on a PR of another shape, a "Merge round not started" comment and no run; when the default branch's side changes a workflow, a refusal saying to merge by hand |
| Let the builder hand a PR to QA while it conflicts with the default branch | `needs-human:blocked` with a comment saying QA wouldn't start, to merge by hand or add `resolve-conflict` (which needs the caller's `pull_request_target` trigger), instead of a silent stall |
| Break the builder's route job (an API error, say) | a red run and one "Not started" comment on the issue or PR saying the route failed, instead of a red run alone |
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

## 10. Optional: run the agent jobs on a runner pool of your own

Each stage's agent job runs on the runner its `runs-on` input names, `"ubuntu-latest"` by
default. The agent jobs are the scoper's and Jira scoper's `scope`, the builder's `build`,
QA's `review` and the CI fixer's `fix`. Every other job runs on GitHub's hosted runners
whatever the input says, including each stage's route, which decides who asked and whether
to run. A caller can point the agent jobs at a cheaper **ephemeral**
pool: a cloud-hosted runner in an account that holds nothing else, or a third-party
ephemeral runner service.

### What it saves, and what it doesn't

The agent job holds its runner for the whole Claude session. Most of that time it is
waiting on the model, and the runner is billed for all of it. A pool lowers the price per
minute but still bills the wait. Running the agent off Actions removes the wait (#41).

These are published rates as of December 2026. Check the providers' current price pages.

| Runner | About $ a minute |
| --- | --- |
| GitHub-hosted Linux, 2-core | 0.006 |
| AWS CodeBuild-hosted runner, ARM small (2 vCPU, 4 GiB) | 0.0034 |
| AWS CodeBuild-hosted runner, ARM medium (4 vCPU, 8 GiB) | 0.007 |

- **A pool also bills each job's start-up** (provisioning and runner registration), which
  hosted minutes don't include. Count about a minute a job, which is 5% of a 20-minute
  scoper run.
- **A pool pays only if the agent job fits a size that costs less than hosted.** On
  CodeBuild that is ARM small. Medium costs more.
- **GitHub's charge for self-hosted runners.** GitHub announced $0.002 a minute for
  self-hosted runners in private repositories, then postponed it. If it comes, an ARM
  small pool saves about $0.0006 a minute, and start-up takes most of that.

### What reaches the pool

Know what you hand the pool before you choose one. Whoever runs the pool, or holds its
account, its logs or its images, could take these:

- **The Claude credential**, in every stage.
- **The builder App's private key**, in `build` and `fix`, which mint the builder's token
  in the job. The key does not expire. It can write Contents and Pull requests on every
  repository the App is installed on.
  - Give a pool you don't fully control a builder App of its own, installed only on the
    repositories that use the pool.
  - Or count the key as shared with the pool's account.
- **The job's `GITHUB_TOKEN`**, read-only. QA's can also read issues, pull requests and
  Actions artifacts.
- **`id-token: write`**, in the `-wif` workflows' agent jobs. Code there can mint a GitHub
  OIDC token for the repository, and any cloud role that trusts this repository's tokens
  broadly accepts it, production included. Trust deploy roles by environment or by
  `job_workflow_ref` (authentication.md, Option 3).
- **What publish trusts from the agent job.** QA's `review` job hands publish the commit
  that gets the `agent-qa` status. The CI fixer's `fix` hands it `head` and `stale`; a
  forged `stale` silences its stop comment. On the pool these are only as trustworthy as
  the pool.
- **The builder's token** in the job's environment and the runner's temp directory, **the
  transcript** on disk and **the repository's code.**

The router and pusher Apps' keys never reach it. No agent job reads them, not even to ask
whether they are set (`tests/runs-on.sh`): a runner that evaluates such a check is sent
the key.

### What a pool must give you

The threat model ([architecture.md](architecture.md), "Threats and controls") takes these
for granted on hosted runners. A pool that lacks one weakens the rows that assume it.

1. **One job per runner, destroyed after it.** Use an ephemeral runner that takes exactly
   one job, never a long-lived one. Use no cache, volume or file system shared between
   jobs, such as a CodeBuild local or S3 cache, or EFS. Anything that outlives a job hands
   the previous section's contents to the next one.
2. **Nothing worth taking.** Use an account, project or subscription of its own, which
   holds nothing but the pool.
   - No network path to anything you run in production: no VPC into it and no peering.
   - No role that another account trusts, and no trust in GitHub's OIDC tokens from these
     workflows: the `-wif` agent jobs hold `id-token: write`.
   - A service role that can write its own logs and use its GitHub connection, nothing
     else: no `codebuild:*` or `iam:*`, no image registry push, no connection
     administration. Code on the runner can use that role, so anything it can change, a
     builder can change.
   - Keep credential files off the image, because the agents can read files on the runner.
   - **A GitHub App connection only.** If the provider can register runners with a
     personal access token or an OAuth app instead, don't: a builder that reaches it holds
     everything that person can reach.
3. **Only these workflows can use it.** Anyone who can run a workflow in the repository
   can name the pool's label. In a public repository, that includes a fork's pull request
   once its run is approved.
   - Restrict the provider's webhook filters, or an organisation's runner group, to the
     caller repositories. Where the setting is offered, also restrict it to
     agent-pipeline's workflows at your pinned tag, such as
     `handinloop/agent-pipeline/.github/workflows/builder.yml@<tag>`.
   - **Give the builder and CI fixer a pool of their own**, a separate project and role,
     ideally a separate account, from the scoper's and QA's. The builder runs code, so it
     must not be able to change the pool QA reviews on.
   - Never share runners with CI or deploys. An agent job must never land on a runner
     that holds deploy credentials, and a deploy must never land on a runner an agent
     has used.
   - In a public repository, require approval before outside contributors' workflows
     run. GitHub advises against self-hosted runners on public repositories at all.
4. **No privileged containers or Docker socket**, unless your `setup-command` can't work
   without them.
5. **A limit above `timeout-minutes`.** The pool's own build or job timeout should exceed
   the longest stage's `timeout-minutes`, and include start-up. Then GitHub's timeout ends
   the job, and the publish job reports it ("A run that lost its runner", below). The
   longest is the builder's: 60 by default. CodeBuild's default build timeout is also 60,
   so raise it.
6. **Egress.** A pool that limits outbound traffic must allow at least:
   - github.com and the Actions service hosts, including the host GitHub serves release
     downloads from (`setup-bun` downloads Bun there);
   - the npm registry, in every stage: `claude-code-action` runs `bun install` when it
     starts;
   - claude.ai, for the Claude Code installer, and the host that installer downloads
     from (read the installer script);
   - api.anthropic.com;
   - for the builder and CI fixer, your build's package registries.

   Try each stage once with the pool's rules before relying on them.

### The runner's own credentials

A cloud-hosted runner has credentials of its own: its service role, and often a token for
the provider's GitHub connection, which is how the runner registers. Code in the
container can usually reach them. Who can run code there depends on the stage:

- **The scoper and QA run no code of the branch's.** They check out the default branch,
  run no `setup-command`, and their agent has no shell or web access. Its tools are
  reading, searching, and writing its output files. It can't call the runner's
  credential endpoints. It may still read files on the runner, which is why guarantee 2
  keeps credential files off the image.
- **The builder and CI fixer run code.** This includes `setup-command`, the build tools on
  their allowlist, and the tests the agent writes. On a pool, treat anything the runner
  can reach as within the builder's reach ([architecture.md](architecture.md), "What is
  left over").
  - The builder App has no Workflows or Administration permission. That is the control
    for "The builder changes CI or workflows".
  - If the connection's GitHub App installation can write workflows, administration or
    rulesets, a builder on that pool can do the same.
  - Before you move the builder there, read that GitHub App connection's installation
    **permissions**, not only its repository access, and limit it to the repositories
    that use the pool.
  - Move the builder only if the installation grants nothing the builder App lacks. If
    it does, keep the builder and CI fixer on hosted runners.

So move the stages over in two steps, behind two switches (below): **the scoper and QA
first**, and the builder and CI fixer once those have run well and the connection's
permissions are checked.

### Sizing

The agent itself is small: Claude Code used about 0.4 GB idle. The builder also runs your
build and tests, so measure them in the pool's size before switching.

One caller measured a Go suite with Postgres 16, cold caches, in a cgroup capped at 4 GiB
and 2 CPUs. That is the size of CodeBuild's ARM small. It ran on x86, not on the pool.

| Step | Time | Peak memory |
| --- | --- | --- |
| `go test -count=1 ./...`, cold | 118 s | 2.5 GB |
| `go vet ./...`, cold | 66 s | 2.3 GB |
| `go vet` and `go build`, warm | under 10 s each | 0.3–0.7 GB |
| `go test -count=1 ./...`, warm | 36 s | 0.35 GB |

The first cold build or test is the peak. Add the agent and about 0.3 GB for the runner,
which gave about 3.2 GB of 4 GiB: about 20% to spare at that moment, and well under half
afterwards. A stage killed for memory ends as a lost runner.

### The image

- **Not every pool has Ubuntu.** CodeBuild has no Ubuntu image for ARM: its ARM images
  are Amazon Linux 2023, with `dnf`, root and no `sudo`.
- **What the agent jobs' steps need:**
  - `bash`, a current `git`, and `curl`, which installs Claude Code;
  - `unzip`, which `setup-bun` uses for the Bun runtime `claude-code-action` runs on;
  - `/usr/bin/python3`, called by that exact path;
  - the usual coreutils;
  - `gh` for QA and the builder, which edits its PR with it; `jq` and `tar` for QA.

  JavaScript actions run on the runner's own Node.
- **Git's own config, for QA.** It must not name a filter, diff, textconv or merge program
  that `claude-code-action` can't tell is safe, such as `diff.pdf.textconv=pdftotext`: it
  then stops before the agent starts. Use the full path of a script outside the checkout.
  Git LFS's settings are fine.
- **arm64.** Check that the `claude-code-action` this release pins, its Bun and the
  Claude Code installer run on arm64 before choosing an ARM pool.
- **`setup-command` runs as written.** If it uses `apt-get`, `sudo` or Docker, give it a
  path for the pool's image. For example, install the distribution's own database
  package and run it as its own user, rather than starting a container. Then the pool can
  stay unprivileged.

### The switch

Keep the pool off until it is set up, and let a repository variable turn it on per stage.
Write the pool's name into the caller, not into the variable. Then no value of the
variable can send an agent job to another runner, such as CI's. The input goes under the
caller job's `with:`. For example, with CodeBuild-hosted runners (project
`my-agent-runner` for the scoper and QA, `my-agent-builder` for the builder and CI fixer),
in `agent-scoper.yml`:

```yaml
jobs:
  scoper:
    uses: handinloop/agent-pipeline/.github/workflows/scoper.yml@<tag>
    with:
      runs-on: ${{ vars.AGENT_RUNNER_POOL == 'true' && format('["codebuild-my-agent-runner-{0}-{1}"]', github.run_id, github.run_attempt) || '"ubuntu-latest"' }}
      # ... the other inputs, as before
```

- `agent-qa.yml` and `agent-jira.yml` take the same line.
- `agent-builder.yml` and `agent-ci-fixer.yml` take it with `vars.AGENT_BUILDER_POOL`
  and their own project, `codebuild-my-agent-builder-{0}-{1}`.
- The input is JSON. A label list is an array, and `"ubuntu-latest"` keeps its quotes.

To go back, delete the variable. The next run of that stage uses hosted runners, and
nothing else changes.

A job whose runner never comes stays queued, for up to a day, and can hold its
concurrency group meanwhile. If agent jobs sit waiting for a runner, check the pool's
webhook and its concurrency quota, or delete the variable.

### Check it

1. Turn on the scoper and QA switch. Label a throwaway issue `agent:scoping`. The
   scoper's agent job should show the pool's runner and write its spec as before.
2. Let a PR reach `agent:qa`. The `review` job should do the same.
3. Once the connection's permissions are checked (above), turn on the builder's switch
   and approve a throwaway spec. Check that the build job ran on the pool and that its
   `setup-command` worked: your tests ran, and nothing was skipped for a missing service.
   Check that its memory stayed under the size, in the provider's metrics.
4. If a step fails for a missing tool, or the job is killed, delete that pair's
   variable. The other pair can stay on the pool.

## Day to day

- **Restart a stage:** answer the escalation. For a build, remove and re-add `agent:build`
  with `needs-human:blocked` still on: the approval removes it, and while the PR is already
  at QA, a revise round or the merge gate, a build without it is refused as "already
  built". For scoping, remove `needs-human:blocked`, then remove and re-add `agent:scoping`.
- **Change an approved spec:** edit it on the branch, then remove and re-add `agent:build`.
  That records a new approval.
- **Let an agent change protected paths:** an admin or maintainer adds `allow:risk-2` to the
  issue, before `agent:build` where the spec needs it: each run reads the label as it starts
  and tells the builder the override is set. A run that started without it stops at the first
  protected path; add the label, then restart the build. If the change is already pushed,
  re-run the failed `risk / protected-paths` check instead. The override counts only
  if the last person to add it has the admin or maintain role, and it is removed
  automatically when the PR merges. The CI fixer isn't given it: a fix that needs a
  protected path is a person's.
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
- **An agent PR conflicts with the default branch** (the default branch moved on; GitHub
  then runs no `pull_request` workflow on the PR, so neither CI nor QA starts): add
  `resolve-conflict` to the PR (admin or maintain role). The route takes the label off,
  and the builder merges the default branch and resolves the conflicts, keeping to the
  approved spec, or stops with an escalation on the PR when it can't. A merge round asks
  for no QA and moves no label. Its comment names each label to take off first
  (`needs-human:blocked` on the PR or the issue; a leftover `agent:qa`, since a label already
  on starts nothing when added again; and `agent:revise` or `needs-human:review`, which are
  from QA's review of the commit before the merge). If it can't read the labels, it says so
  and names every one to check. Read the
  merge commit, take those off, then add `agent:qa`. It refuses, with a comment, when the
  default branch's side changes `.github/workflows/`, which the builder App can't push
  (merge that by hand), and for a PR that isn't this repository's `agent/issue-<n>` into
  the default branch. A round whose branch already has the commit says "Nothing to
  merge". The caller needs the `pull_request_target` trigger (starter
  `agent-builder.yml`). If the builder hands a PR on while it conflicts, publish stops it
  with `needs-human:blocked` and says so, rather than labelling `agent:qa` for a QA run
  GitHub won't start.
- **A stalled item:** the scheduled gate-handoff run reminds on items waiting on a person,
  on a stage label still there after `stall-hours` (its run likely died: a lost runner or
  a cancelled run), and on an agent PR that neither it nor its issue carries a pipeline
  label on. Each reminder names the label that moves it on.
- **A run that lost its runner or hit its time limit:** the stop comment says so, quoting
  GitHub's annotation; a lost runner keeps no log. For the builder, a timeout's comment
  also says whether that run pushed before the limit. Work pushed so far is on the branch:
  restart the stage, or raise `timeout-minutes`. If your runner pool (step 10) loses
  runners often, delete its switch to go back to hosted runners.
- **Give QA more rounds:** an admin or maintainer comments exactly `Agent-Fix-Reset` on the
  issue; QA counts its rounds from there, and the CI fixer its attempts. The CI fixer's
  attempts are the router App's `agent:ci-fix` labels on the issue, one per attempt (each
  starts other workflows that do nothing, as any label does); `max-attempts` caps them.
- **Roles:** "admin or maintain" means the repository role GitHub reports as `role_name`.
  Custom roles don't count; give approvers the maintain role.
