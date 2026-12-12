# Architecture and threat model

## Principles

- **The tracker is the state machine.** An agent acts only on an issue in its trigger
  state, and the workflow, not the agent, moves it on.
- **People own the gates.** Spec approval (admin or maintain role), merge and deploy are
  human actions. Agents and machine accounts can request a gate but never pass one.
- **The builder never grades its own work.** QA is a separate agent, reading its
  instructions from the default branch.
- **Deterministic code for control, the model for judgement.** Transitions, tiers,
  budgets and CI results are computed by workflow steps.
- **Trusted records come only from jobs that run no agent code.** An agent can run code,
  and code can read any token in its job.
- **Every loop has a budget**, and a run that stops, fails or does nothing ends at a person.

## States

| Label | Set by | Next |
| --- | --- | --- |
| `agent:scoping` | a person with write access | `needs-human:spec-approval`, `needs-human:clarify` or `needs-human:blocked` |
| `needs-human:clarify` | publish job | a person answers or splits, then re-adds `agent:scoping` |
| `needs-human:spec-approval` | publish job | a person (admin or maintain) adds `agent:build` |
| `agent:build` | a person (admin or maintain) | `agent:qa` on the PR, or `needs-human:blocked` |
| `agent:qa` (PR) | router App, or a person (admin or maintain) | `needs-human:review` and the `agent-qa` status (a pass with every required check green); `agent:revise` (changes needed); or `needs-human:blocked` (the round limit, or a pass while a check only a person can clear fails: `protected-paths` waiting for `allow:risk-2`, or `spec / pin`) |
| `agent:revise` (PR) | router App only | `agent:qa`, or `needs-human:blocked` |
| `needs-human:review` (PR) | router App (from anyone else but an admin or maintainer, removed) | a person merges |
| `apply-patch`, `merge-main` (PR) | a person (admin or maintain) | removed when the push lands or is refused; the person restarts the stage |
| `resolve-conflict` (PR) | a person (admin or maintain) | removed by the builder's route whatever it decides; a merge round, then a "Merged" comment (it moves no label, so the stage label still records where the PR is, and names each label to take off before adding `agent:qa`) or an escalation on the PR |
| `needs-human:blocked` | any publish job, spec-pin, protected-paths | a person answers and restarts the stage |
| `allow:risk-2` | a person (admin or maintain) | removed on merge |

## Three jobs per agent workflow

```
route (no agent code)          agent                                publish (no agent code)
- who asked, which role        - builder App token (builder, fixer)  - reads .agent-out/ as data
- records approvals            - or read-only GITHUB_TOKEN, no shell - posts as github-actions[bot]
- pins inputs to files           (scoper, QA)                         - moves labels as the router App
                               - writes .agent-out/                  - commits the scoper's spec
```

Trusted steps never share a job with the agent: an agent can write `$GITHUB_ENV` or
`$GITHUB_PATH`, or replace files a later step runs. Outputs cross jobs only as artifacts,
which the publish job treats as data: it strips any `<!-- agent:` marker lines before
adding its own.

## Identities

| Identity | Where it exists | Permissions | Trusted for |
| --- | --- | --- | --- |
| `github-actions[bot]` | route and publish jobs | per job, at most issues/pull-requests write | the only author whose marker comments routing reads |
| Router App | route and publish jobs | Issues, Pull requests | labels that start the next workflow (`agent:qa`, `agent:revise`) |
| Builder App | builder and CI fixer agent jobs; the scoper's publish job, which commits the spec and opens the draft PR | Contents, Pull requests (no Issues, no Workflows) | nothing |
| Pusher App (optional) | the apply-patch job only, after every check, from an environment limited to the default branch | Contents, Workflows | nothing: it pushes what an admin or maintainer labelled |

Labels applied with `GITHUB_TOKEN` don't start other workflows, which is why the
hand-offs use the router App. Workflows that accept a bot's label check it came from
`<router-slug>[bot]`.

## Pinned inputs

- **The spec** is the file at the commit recorded when a person added `agent:build`.
  The builder and QA read that version, never the branch's current one, and `spec-pin`
  fails the PR if the file changes afterwards.
- **QA findings** for a revise round are the latest verdict posted by `github-actions[bot]`.
- **Approval records and verdicts** are matched by author (`github-actions[bot]`) and by
  marker; a comment with the right marker from anyone else is ignored.

## Threats and controls

| Threat | Control |
| --- | --- |
| Injected text in an issue, PR, log or Jira field steers an agent | the scoper, which reads issue comments anyone may write, holds a read-only token and no shell, and writes one file that its publish job commits; the builder isn't given `gh pr view` (it still has `Bash(git:*)` and its build tools, which can run `gh`, so this is a narrower default, not a wall); agents treat text as data; tool allowlists per role; agents can't post or label; outputs are posted by workflows |
| An agent forges an approval or a verdict | only `github-actions[bot]` records count, and no agent job holds a token that can post as it |
| A machine account (or a Claude cloud session) approves a spec | `agent:build` counts only from the admin or maintain role (`role_name`); refusals end green with a comment |
| The branch changes between a person's approval and the record | the route job refuses if the branch's last push isn't the commit it records, or came after the label |
| The builder edits the spec it was approved against | `spec-pin` (required check) |
| Another PR at an agent PR's head commit inherits its green checks (a check or status belongs to a commit) | `spec-pin` fails any PR whose head commit another open PR shares, a fork's included, when either is an agent's branch in this repository; the copy's failing check, on the same commit, turns the agent PR red too until the copy is closed and the agent PR's check re-run |
| A merge round (`resolve-conflict`) runs on `pull_request_target`, which has the caller's secrets | the caller runs as it is on the default branch; the job's `if` lets in only a person's label, and the route checks the rest before fetching anything, refusing with a comment otherwise: it proceeds only for a same-repository `agent/issue-<n>` PR into the default branch, labelled by a person with the admin or maintain role, whose issue has a spec approval record; the agent job then holds only the builder App token, as in a revise round. The branch is code people with write access could push, as it is for a revise round on `pull_request` |
| A person re-adds `agent:build` and starts a second build of finished work | the builder's route refuses it on a closed issue, or while the PR is at `agent:qa`, `agent:revise` or `needs-human:review` with nothing blocked; a restart (`needs-human:blocked`) still builds |
| Path-filtered CI can't be a required check by name, so a PR could merge before a CI run it should have had | the optional `ci-required` status, set from the default branch's copy on `workflow_run`, from every run of the listed workflows on the commit |
| The builder edits its reviewer's instructions | QA runs from the default branch and reads the PR as files outside its working directory |
| The builder changes CI or workflows | the builder App has no Workflows permission; GitHub refuses the push |
| An agent changes payments, auth, infra or its own rules | the required `protected-paths` check: lists from the default branch, renames checked by their old path, agent PRs must target the default branch, and the override counts only if an admin or maintainer added it. A person's PR that the builder App pushed to (by the activity log, failing closed until the log shows the head's push) is judged the same way, with the override on the PR |
| An agent skips QA by adding `needs-human:review` itself | the required `agent-qa` commit status, set only by the QA publish job on the exact commit QA reviewed; gate-handoff removes the label unless the router App or an admin or maintainer added it, so the merge handoff never reads as QA's pass |
| A workflow change lands that a person didn't read | `apply-patch` takes only the latest unedited `github-actions[bot]` workflow-changes comment made before the label, from an admin or maintainer; paths under `.github/workflows/` only, no binary, symlink, submodule, rename or copy; the fence is longer than any backtick run in the diff, and is read the way GitHub renders it; a diff holding a carriage return, control character, or bidi or zero-width character is refused; the label's last addition must be the sender's, and a newer diff posted after it refuses the run; the commit carries the patch's sha256 |
| The branch runs code in the job that holds the pusher key | the apply-patch caller runs on `pull_request_target` (the default branch's copy); the branch is checked out as data with hooks off, linted with a blank actionlint config; the token is minted after every check and given to the push step only; no force push |
| A run dies without reporting (lost runner, cancel) | publish jobs quote GitHub's annotation for a lost runner or timeout; the scheduled reminder catches a stage label left behind, and an agent PR with no pipeline label on it or its issue |
| An agent job runs on a caller's own runner pool (`runs-on`) | the input moves the agent job only; route (QA's included) and publish stay on hosted runners. The agent job never reads the router or pusher App's key, not even to ask whether it is set, and reads other jobs' outputs only from steps that hold no secret's value (`tests/runs-on.sh`). What does reach the pool is named in setup.md step 10: the Claude credential, the builder App's key (`build`, `fix`), `id-token: write` in the `-wif` copies, and the outputs publish trusts. The pool's guarantees are the caller's: one job per ephemeral runner with nothing shared between jobs, an account holding nothing else with a role that reaches only its logs and a GitHub App connection, only these workflows on it, a separate pool for the builder, no privileged containers, and the builder kept off it unless that connection grants nothing the builder App lacks |
| Someone edits a `github-actions[bot]` record (people with write access can edit others' comments) | records count only if never edited; QA rounds are counted from label events, which can't be edited |
| A fork opens a PR from a branch named like an agent's | publish jobs ignore cross-repository PRs; the CI fixer takes the PR number from the run itself |
| A fork names its branch `agent/issue-<n>` | every job holding secrets requires a same-repository event |
| Runaway runs | `max-turns`, `timeout-minutes`, fix-round and QA-round limits, quiet-run detection. Both limits count records the agent can't touch: QA rounds are the router App's `agent:qa` label events on the PR, CI-fix attempts its `agent:ci-fix` label events on the issue (the builder App has no Issues permission) |
| Secrets leak through agent output | the deny rules make reading the environment and `/proc` harder (they don't stop an allowed interpreter: `python3`, `node`, `npm`, `npx`, `go` or `make` in the builder's default tools reads both); what bounds a leak is each token's scope and that publish jobs scan everything they post for secret patterns, and the builder's, scoper's and QA's transcripts are scrubbed |

## What is left over

- **A runner pool's own credentials are in the builder's reach.** On a cloud-hosted
  runner (setup.md step 10), code in the job can usually reach the runner's role and its
  GitHub connection's token. The builder and CI fixer run code, so on such a pool the
  builder App's missing Workflows permission is no longer the whole control, unless that
  connection's installation lacks it too. Nothing here can check that; setup.md step 10
  asks a person to.
- **On a runner pool, what publish trusts from the agent job is as trustworthy as the
  pool.** Publish posts `agent-qa` on the commit QA's `review` job hands over, and the CI
  fixer's publish believes its `fix` job's `head` and `stale`. On hosted runners those
  jobs are GitHub's; on a caller's pool, whoever runs the pool could forge them. The
  builder App's private key is in `build` and `fix` there too.
- **The tool lists keep agents to their jobs; they are not a sandbox.** The builder and
  CI fixer get `Bash(git:*)` and your `build-tools` (`make`, `npm`, `npx`, `node`, `go` and
  `python3` by default), and any of them runs arbitrary code: `git -c alias.x='!sh -c …' x` does too.
  So an agent in those jobs can read its environment, `/proc` and the builder App's token
  (which `actions/checkout` writes into `.git/config`), whatever the deny rules say, and
  whether a command with a redirection or a subshell is allowed is down to Claude Code's
  own parsing of `--allowedTools`. The scoper, QA and the Jira scoper have no shell. What
  bounds the builder is the token's scope (above), the required checks, and a person's
  merge. A `git` wrapper (only safe subcommands, no `-c`) would close nothing here: the
  only jobs with `Bash(git:*)` also have the build tools. If you set `build-tools` to
  empty, `git` alone still runs programs through `-c` and aliases.
- **An agent writes only what its allow rules name.** Every agent job runs Claude Code with
  `--permission-mode default`, so a call no allow rule covers is refused. claude-code-action
  would otherwise pick auto mode for a job without `allowed_bots` (the scoper, a Jira scoper
  without it), and auto mode can allow what no rule names. The scoper, QA and the Jira scoper
  may write only their `.agent-out/` file: `Edit(./.agent-out/<file>)`, which covers the
  Write tool too. A `Write(<path>)` rule grants nothing: QA's verdict was refused this way on
  every run on handinloop/books#151. `tests/allowed-tools.sh` keeps both so.
- **The builder job holds the builder App token while it runs code**, so a hijacked
  builder could push to any branch the token reaches (not only `agent/*`; nothing in
  GitHub limits an App to a branch prefix) or edit PRs, though not issues or workflows.
  A push to a person's open PR is caught: `protected-paths` treats a PR the builder
  pushed to as an agent's, by the repository's activity log. A push to a branch with no
  PR is not, until one is opened; nor is a PR the builder opens into a person's branch
  that the person merges there (the log records the merge as theirs). For repositories
  with high-risk code, split further: a read-only agent job uploads a patch, and a
  trusted job pushes it.
- **The round and attempt counts trust a label's name.** QA rounds and CI-fix attempts
  count label events by the label's name. If an App with Pull requests write can rename
  repository labels (unconfirmed), a hijacked builder could rename `agent:qa` or
  `agent:ci-fix` and create a fresh one, and the counts would restart. Deleting the label
  instead stops the CI fixer (fails closed). Watch for label renames in the audit log.
- **Overrides last until merge.** `allow:risk-2` on an issue, or on a person's PR the
  builder reached, covers every later push to that PR until it merges, including further
  protected changes. Remove it when the change it was for is in.
- **The activity log can't always answer.** A PR whose head the log doesn't show (a
  renamed branch, or one older than the log keeps) fails `protected-paths` closed; a
  re-run won't clear it, a new commit will. A branch name the builder ever pushed to
  stays "reached" for any later PR from that name, which over-blocks.
- **Pull-request workflows run the PR's own copy.** The builder can't change workflow
  files, but a person's PR could weaken a caller. CODEOWNERS on `.github/` is the
  backstop; an organisation ruleset's required workflows give a hard guarantee.
- **The Claude credential is in the agent's environment.** It gives no GitHub access, but
  treat a suspected leak as you would any secret: rotate it. With workload identity
  federation (the `-wif.yml` workflows) nothing is stored, but the agent job holds
  `id-token: write`, so code it runs (the builder's `setup-command` included) can mint a
  GitHub OIDC token for the repository. Its subject is the one a typical deploy role
  trusts (`…:ref:refs/heads/<default branch>`), so a role trusted by repository and
  branch is within an agent's reach: trust deploy roles by environment or by
  `job_workflow_ref` instead (docs/authentication.md, Option 3).
- **Transcripts** are kept, scrubbed, by the builder, scoper and QA jobs, as the run's
  `agent-transcript-<stage>-*` artifact for 7 days. When QA writes no verdict, its "quiet run"
  escalation (or a failed review's) quotes the tool calls the agent was refused and its last
  message. The CI fixer and the Jira scoper keep none yet.
- **The person landing a patch decides on what they read.** `apply-patch` guarantees the
  bytes match the comment they were shown, not that the change is safe; read workflow
  diffs as carefully as any other change to CI.
- **The read-to-approve window.** The route job checks the branch didn't move after the
  approval label, not between a person reading the spec and adding the label. The
  approval comment names the commit approved; check it matches what you read.
- **The Jira override label** can be added by anyone who can edit the Jira issue. Restrict
  who can edit labels in the Jira project, or don't use `allow-risk-2` there.
