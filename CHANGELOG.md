# Changelog

## Unreleased

## 0.9.1

- **The builder is told when `allow:risk-2` is set.** Its rules (`starter/.claude/agents/builder.md`, `CLAUDE.agent-rules.md`) let it change a risk:2 path only when its prompt says the person's override is set, and the prompt never did.
  - **What went wrong:** the route read the label and the guard hook let the edits through (`ALLOW_RISK2`), but the agent, which may not read environment variables, usually stopped with "blocked path" and asked for a label that was already on. Restarting the build stopped it again.
  - **The fix:** when the route finds the override (on the issue, last added by an admin or maintainer), the builder's prompt says it is set, and that it covers only the risk:2 paths the approved spec or a merge round's conflict calls for. Without it the prompt says nothing, and the builder still stops. Build, revise and merge rounds all get it. Who may set the override, and the required `protected-paths` check, don't change.
  - **Tests:** a new `tests/risk2-override.sh` checks that the prompt states the override only on the route's `allow2`, in the words the starter's rules look for, in the `-wif.yml` copy too. `tests/builder-route.sh` covers who the override counts from.
  - Callers need no change. Add `allow:risk-2` before `agent:build`: each run reads it as it starts.

## 0.9.0

- **The default `model` inputs move to Claude Opus 5.6 and Sonnet 5.6.** `claude-opus-5-6` for the scoper, builder, QA and Jira scoper, and `claude-sonnet-5-6` for the CI fixer (from `claude-opus-5-5` and `claude-sonnet-5-5`), in the `-wif.yml` copies too. Prices per token are the same.
  - **`claude-code-action` moves with them.** The 5.6 models need Claude Code 2.1.354 or later. The pinned v1.0.290 installs 2.1.332, and the newest release, v1.0.298, installs 2.1.345. So the pin is a commit on the action's `main` that installs 2.1.355, until a release includes it. `tests/action-pin.sh` checks that every workflow uses the same pin.
  - **The builder and CI fixer push another way.** `claude-code-action` now takes the header `actions/checkout` leaves out of git's config while the agent runs, so git gets the token from the action's credential helper. It is the same builder App token, with the same permissions.
  - **Upgrading callers:** callers that don't set `model` get the new models with no change. Opus 5.6 needs 30-day data retention: an organization with zero data retention that doesn't cover it gets an error. On a Claude Enterprise plan, an admin has to turn the 5.6 models on first. To stay on the 5.5 models, set `model: claude-opus-5-5` (or `claude-sonnet-5-5` for the CI fixer) in the caller.
    - **QA on your own runners (`runs-on`):** the action now stops, before the agent starts, when the runner's git config names a filter, diff, textconv or merge program that it can't tell is safe, such as `diff.pdf.textconv=pdftotext`. Git LFS is fine. Unset it on the runner (its image or git config), or give the full path of a script outside the checkout.
    - **CI fixer:** the action now also refuses a run when a bot missing from `allowed_bots` started the CI run it follows. That covers a person re-running CI on a commit `apply-patch` pushed: the fixer fails there, and a person fixes that CI run.

## 0.8.2

- **Re-running only a failed job finds the earlier job's output in every workflow, not just the builder.** Artifacts carry the attempt number of the job that uploaded them, and re-running only a failed job keeps the jobs before it from the earlier attempt. The scoper, Jira scoper, CI fixer and QA downloaded with their own attempt's number, so after "Re-run failed jobs":
  - a re-run publish job found no agent output and reported a quiet run ("the scoper wrote no spec", "no spec written", "no verdict written"), or, in the CI fixer, lost the fixer's question, though the agent had finished;
  - a re-run scope or fix job couldn't find its input from the route, and failed.
  - **The fix:** as in 0.8.0's builder, each uploading job outputs `attempt`, and each download names `needs.<job>.outputs.attempt`, falling back to the current attempt when that job didn't run. The output is GitHub's own run attempt, not a step's, so agent code can't set it.
  - **Tests:** a new `tests/artifact-attempts.sh` checks every artifact download in every workflow, the `-wif.yml` copies included, and fails on one it can't match to an upload rather than skipping it.
  - Callers need no change.

## 0.8.1

- **`scripts/create-labels.sh` creates `resolve-conflict`.** Its description in `starter/labels.json` was 107 characters and GitHub refuses one over 100, so the script failed at that label (the last in the file, so the others were created). The description is now 100 characters with the same meaning.
  - **Tests:** a new `tests/labels.sh` fails on any starter label GitHub would refuse: a name over 50 characters, a description over 100, or a color that isn't six hex digits. It also fails on a malformed file (not a non-empty array, or a label missing its name, description or color), which would otherwise pass as nothing too long.
  - **Upgrading callers:** if `create-labels.sh` failed for you at v0.8.0, run it again from this release, or create `resolve-conflict` by hand. A repository that already has the label needs no change.

## 0.8.0

- **A `resolve-conflict` label has the builder merge the default branch into a conflicting agent PR.**
  - **What went wrong:** when the default branch moves on and an agent PR conflicts with it, GitHub runs no `pull_request` workflow on the PR, so neither CI nor QA starts and a review starts nothing. `merge-main` refuses a conflict by design. The only ways forward were a hand merge, or re-adding `agent:build`, which re-approves the spec and runs a whole build to merge.
  - **The fix:** an admin or maintainer adds `resolve-conflict` to the PR. The caller runs `builder.yml` on `pull_request_target` (which runs on a conflicting PR, from the default branch's copy of the caller). The route takes the label off whatever it decides, so it is never left on, and starts a merge round only for a same-repository `agent/issue-<n>` PR into the default branch whose issue has a spec approval record, and only when the branch doesn't already have the default branch. Anything else gets a "Merge round not started" comment on the PR saying why: a sender without the role, a branch from another repository, a PR into another branch, another branch name, or a default branch whose side changes `.github/workflows/` (the builder App can't push that merge: merge it by hand).
  - **The round:** the builder merges the default branch at the commit the route saw and resolves the conflicts, keeping to the approved spec, or escalates. `starter/.claude/agents/builder.md` gains a merge-round section: merge exactly that commit, change nothing else, and stop if the branch already has it. Publish checks that the branch now contains that commit before saying "Merged". A merge round asks for no QA and moves no label, so the stage label still records where the PR is (and the issue route still refuses a second build). Its comment names each label to take off before adding `agent:qa`: `needs-human:blocked` on the PR, the issue or both, a leftover `agent:qa` (a label already on sends no `labeled` event), and an `agent:revise` or `needs-human:review`, which are from QA's review of the commit before the merge. It says to let a running revise round finish first. If it can't read the labels, it says so and names every label to check. A round whose branch already had the commit when it started says "Nothing to merge" rather than stopping. The builder prompt drops its acceptance-criteria line in a merge round. A PR of the wrong shape is refused before the secrets check, so it isn't asked for secrets. A stop is an escalation comment on the PR, and a workflow change found in a round says to add `resolve-conflict` again once it lands. A merge round's publish mints no router token, since it moves no label. Publish downloads the agent's output from the build job's own attempt, and the build job its input from the route's, so re-running only a failed publish or build job still finds them (before, re-running only the build job of a revise round ran it without QA's findings).
  - **`merge-main`'s conflict refusal** now points at `resolve-conflict`, unless the default branch's side changes a workflow.
  - **Starter:** `agent-builder.yml` gains the `pull_request_target` trigger and the label in its `if`; `labels.json` gains `resolve-conflict`; `CLAUDE.agent-rules.md` gains a merge-round rule and the label in its list.
  - **Tests:** `tests/builder-route.sh` and `tests/builder-publish.sh` cover each case; `tests/apply-patch.sh` the new pointer.
  - **Upgrading callers:** add `pull_request_target: types: [labeled]` to your `agent-builder.yml` and `github.event_name == 'pull_request_target' && github.event.label.name == 'resolve-conflict'` to its job's `if` (see the starter), create the `resolve-conflict` label (`scripts/create-labels.sh`), and paste the new agent rules into `CLAUDE.md`. Without them nothing changes.
- **The builder doesn't hand a conflicting PR to QA.** Labelling it `agent:qa` started nothing (GitHub runs no `pull_request` workflow on a PR with a conflict), so the PR sat with no QA run, no block and no comment until the stall reminder. Publish now reads the PR's `mergeable` (waiting up to a minute while GitHub works it out) and, on a conflict, stops with `needs-human:blocked` and a comment saying to merge by hand or add `resolve-conflict` (which needs the caller's new trigger, above). When GitHub hasn't decided, it hands on as before, with a warning. The stop itself needs no caller change.
- **A builder route that fails says so.** `build` and `publish` are skipped when the route fails, so an API error there (or in recording an approval) left a red run and nothing on the issue or PR. A new `route-failed` job, which runs no agent code, posts one "Not started" comment on the issue or PR saying the route failed and how to retry, and isn't repeated while it's the latest comment. A route that hits its time limit (which GitHub can report as cancelled) is said the same way, and so is a cancel whose cause GitHub won't say (with a warning); any other cancel says nothing. A refusal is still a green route with its own comment. Callers need no change.
- **A builder run that pushed nothing since it started is a quiet run.** The build job records the branch head before the agent runs, and publish stops with "quiet run" when the branch is still there, as well as when it is where the route saw it: the branch can move between the two while the build job waits for its turn. Callers need no change.
- **A builder timeout says whether the run pushed.** The stop comment now says that a timeout leaves no fault in the log to fix, and whether the run pushed to `agent/issue-<n>` before the limit (from the branch's head against the route's), so you know whether the next run picks up work. Callers need no change.
- **QA decides who asked in a route job of its own** (#41). QA's `review` job used to decide who asked and check the Claude credential and the router App's key, then run the agent. That check sent the router key's value to whichever runner took `review`, a caller's own pool included, though the job never used it.
  - **The fix:** a new `route` job, on GitHub's runner whatever `runs-on` says, makes the same decision with the same step. `review` runs only when it says so. `setup` and `publish` read it as they read `review` before.
  - **What's the same:** who may ask, the "Not started" note, and every verdict.
  - **What's new:** each QA run starts one more short job.
  - Callers need no change: `route` needs no permission `review` didn't already have.
- **Running the agent jobs on a runner pool of your own is written up** (#41).
  - **`docs/setup.md` step 10 (new):**
    - what a pool saves, and that it still bills the wait on the model;
    - what reaches it: the Claude credential, the builder App's key, the job's `GITHUB_TOKEN`, `id-token: write` in the `-wif` copies, and the outputs publish trusts. Never the router or pusher key;
    - what it must give you: one job per ephemeral runner with nothing shared; an account holding nothing else, whose role reaches only its logs and a GitHub App connection; only these workflows on it, with a separate pool for the builder; no privileged containers; a timeout above `timeout-minutes`; and the egress it needs;
    - the runner's own credentials: on a cloud-hosted runner they are within the builder's reach, so the builder moves only if the runner's GitHub connection grants nothing the builder App lacks;
    - sizing, the image's tools, a per-stage switch, and how to check it.
  - **`docs/architecture.md`:** a threat-model row, and two "What is left over" entries.
  - **Inputs:** each `runs-on` input's description points at step 10.
  - **Tests:** `tests/runs-on.sh` holds the input to the agent job alone, that job to the secrets it needs (a check that one is set counts), and the other jobs' outputs it reads to steps that hold no secret's value. `tests/setup-note.sh` now finds QA's gate in `route`.
  - Callers need no change.

- **This repository's release tag is created with the release App's token.** The `v*` tag ruleset restricts creations, and `GITHUB_TOKEN` isn't on its bypass list (the settings don't offer it), so `release.yml` couldn't create `v0.7.7`. Its `tag` job now only decides, with a read-only token, and hands the tag, the commit and the notes to a new `publish` job. That job runs only when there is a release to make, in the `release` environment, and creates the tag and the release with the release App's token (contents only). The App goes on the tag ruleset's bypass list (CONTRIBUTING.md "Releases"). `tests/release-flow.sh` covers the hand-off, the publish step's refusals and the wiring.
  - Callers aren't affected: this is the repository's own release.

## 0.7.7

- **A missing App key is said on the issue or PR** (#37).
  - **What went wrong:** the scoper, builder and CI fixer declared `BUILDER_APP_PRIVATE_KEY` and `ROUTER_APP_PRIVATE_KEY` as `required: true`, and QA declared `ROUTER_APP_PRIVATE_KEY` that way. A caller without them failed while GitHub evaluated `secrets`, before any job ran. The run had no log and the issue got no note: the only trace was the run's annotation. That happens to a repository whose keys are in another repository, or in an organization secret not shared with it.
  - **The fix:** the keys are now `required: false`. Each route checks for the keys its stage mints with, beside the Claude credential, and hands what's missing to the setup job. Its "Not started" note now names each missing key, and says how to get a new one: the App's settings, Private keys. An Actions secret can't be read back from another repository.
  - **CI fixer:** it doesn't mint its router token without the key, and keeps its quiet rules (a stale run, a PR a person owns).
  - **Keyless copies:** the `-wif.yml` copies keep the setup job for the App keys.
  - **Tests:** `tests/setup-note.sh` covers each missing-key case and checks that no App key is declared required again. `tests/wif.sh` now expects the setup job in the copies.
  - Callers need no change.

## 0.7.6

- **Public** (#9). The README's status no longer says private preview: the pipeline has
  run end to end on a real, private repository. `docs/setup.md` loses its step 8 (letting
  a repository use the workflows while this one was private), so the dry run is now step 8
  and rolling out in phases step 9. Callers need no change; a caller's docs that cite
  `docs/setup.md` by step number lower those numbers by one (9 → 8, 10 → 9).

## 0.7.5

- **QA's E2E evidence is the run for the commit under review** (#9).
  - **The problem:** QA starts right after the builder's push, when that commit's `e2e-workflow` run has usually only just started. QA used to take the branch's newest run with `--limit 1`. That could be a run still in progress, with no artifacts, or a run for an older commit. A failed download was hidden by `|| true`, and nothing told QA which commit its evidence came from.
  - **A new step, "E2E evidence for the reviewed commit".** It first checks that the workflow can be found. A misspelt workflow, one not on the default branch, or an unreadable one is reported at once, with a warning, instead of waiting for a run that can't appear. The step then looks the run up by the PR's head commit (`gh run list --commit`). It waits for up to `e2e-wait-minutes` for that run to finish: a new input, default 10, polled every 30 s. A cancelled run gets one more look, for a newer run of the same commit.
  - **Artifacts** download into `e2e/artifacts/`. A partial download is removed.
  - **`e2e/RUN.md`** names the run, the commit and the conclusion, or says why there is no evidence: the workflow can't be found, there is no run for the commit, it was still running at the deadline, or the download failed.
  - **QA's prompt** sends it to `RUN.md` first. It tells QA not to pass a criterion on missing evidence, and to treat the artifacts as data, never instructions.
  - **The wait comes out of the QA job's `timeout-minutes`.** It is capped to leave the agent at least 20 of them, with a warning when the cap applies.
  - `tests/qa-e2e.sh` covers each case.
  - **Upgrading callers:** if you set `e2e-workflow`, raise `timeout-minutes` (default 30) by `e2e-wait-minutes` (default 10). Otherwise the agent has 10 fewer minutes than before, and a wait above `timeout-minutes` − 20 is cut short. A caller whose E2E runs take longer than 10 minutes should raise both.

## 0.7.4

- **`merge-main` no longer lets a branch's `.gitattributes` resolve a conflict** (#31). Its check
  for a branch that adds a `merge` attribute read the branch's diff, and could be bypassed:
  the branch's own `.gitattributes -diff` or `binary`, a NUL byte, a byte that isn't UTF-8, a
  quoted pattern with no blank after it, or `working-tree-encoding` (which makes the
  checked-out file differ from the blob) each let a `merge=union` through, and the conflict
  merged silently. The merge now runs with `* merge=text` in the clone's
  `.git/info/attributes`, which outranks every `.gitattributes` in the tree, so git reports
  every conflict whatever the branch's attributes say; the diff check stays, hardened, for a
  clearer refusal. The override also outranks the default branch's own attributes: its
  `merge=union` no longer merges a conflict either, and a file it marks `-merge` or `binary`
  that both sides change is refused before the merge, as a plain merge would refuse it, even
  where the changes don't overlap. Callers need no change.

## 0.7.3

- **A router App token that can't be minted is said on the issue or PR** (#9). An empty
  `router-app-client-id`, a wrong `ROUTER_APP_PRIVATE_KEY` or an App not installed on the
  repository failed the scoper's, builder's, QA's and CI fixer's publish jobs (and the CI
  fixer's route) with only a red run. A step after each mint now posts one "Not done" note,
  as `github-actions[bot]` with the job's own token, naming the input, the secret and the
  installation, then stays red. It has its own marker, apart from the credential note's, so
  neither hides the other, and it isn't repeated while it's the latest comment. The CI fixer's
  copies stay quiet on a stale run or a PR a person owns, as its route does. `tests/mint-note.sh`
  covers the note and checks every router mint is followed by it. Callers need no change.

## 0.7.2

- **QA can write its verdict.** Its allow rule was `Write(./.agent-out/verdict.md)`, but
  Claude Code scopes file writes with `Edit(<path>)` rules (they cover the Write tool), and a
  `Write(<path>)` rule grants nothing. QA passes `allowed_bots`, so claude-code-action runs it
  in the default permission mode rather than auto mode, and the write was refused: every QA run
  on handinloop/books#151 reviewed the PR, then stopped with "quiet run: no verdict written"
  (0.7.1's diagnostics named the refused `Write`). QA, the scoper and the Jira scoper now allow
  `Edit(./.agent-out/<file>)` (the CI fixer's broad `Edit` already covered its file; its rule
  changes to match). The scoper had worked only because its job ran in auto mode, which
  claude-code-action picks without `allowed_bots` and which can allow what no rule names: every
  agent job now sets `--permission-mode default`, so the allow rules decide in all of them.
  `tests/allowed-tools.sh` fails on a `Write(<path>)` rule, on a prompt's `.agent-out` file no
  rule covers, and on an agent job without `--permission-mode default`. Callers need no change.

## 0.7.1

- **A QA run that writes no verdict says why.** On handinloop/books#151 QA stopped twice
  with "quiet run: no verdict written", and its log held only `permission_denials_count: 1`.
  QA and the scoper now keep a scrubbed transcript (the `agent-transcript-<stage>-*`
  artifact, 7 days), as the builder does, and QA's "quiet run" escalation (and a failed review's) lists the tool
  calls the agent was refused and quotes its last message (fenced, `<!--` broken up, and
  withheld if it holds anything secret-like). Callers need no change.

## 0.7.0

- **A release pull request can be opened from GitHub**: Actions → **release-prepare** →
  Run workflow, with the version. It runs `scripts/release.py`, commits the result on
  `release/vX.Y.Z` as a release App's bot, and opens the pull request, so CI runs on it
  (one made with `GITHUB_TOKEN` would start none). It needs a GitHub App with Contents and
  Pull requests write, in `RELEASE_APP_CLIENT_ID` and `RELEASE_APP_PRIVATE_KEY` of a
  `release` environment limited to the default branch (CONTRIBUTING "Releases"). This
  repository's own process only: callers need no change.

## 0.6.0

**Tagged before this section existed.** `v0.6.0` was created directly on #17's merge
(`fd48141`), without the release pull request, so at that tag these entries are still under
Unreleased and the starter callers and README pin `@v0.5.0`. The workflows at the tag are
the ones described here. A caller copied from the `v0.6.0` starter should pin `@v0.6.0`
(or `fd48141`) itself.

- **Private repositories: the builder, CI fixer, QA and `spec / pin` fetch with the job's
  token.** Their checkouts keep no credentials (`persist-credentials: false`), and the
  `git fetch` that followed went out anonymously, which a private repository refuses. On
  handinloop/books the builder refused every approval as "no branch agent/issue-150",
  though the branch was there. QA, the CI fixer and `spec / pin` (on an approved agent PR)
  would have failed the same way. Each fetch now sends the step's `GITHUB_TOKEN` as an HTTP
  header through the environment, as `apply-patch` already did for its push: it is never
  written to `.git/config`. The header is built with `base64 | tr -d '\n'`, not GNU-only
  `base64 -w0`, so QA's job (and `apply-patch`'s) also works on a macOS self-hosted runner.
  Callers need no change. `tests/fetch-auth.sh` fails on any workflow that fetches another
  way, and the route and spec-pin tests check the token reaches the fetch.

- **Releases are prepared by a script and tagged by a workflow** (#15).
  `scripts/release.py X.Y.Z` moves the Unreleased entries into a `## X.Y.Z` section and every
  starter and README pin to `@vX.Y.Z`, refusing (and changing nothing) when the version isn't
  newer, Unreleased is empty or the tag exists. On merge, `.github/workflows/release.yml`
  finds the commit that introduced the heading, checks its pins with `tests/release.sh`, and
  creates the `vX.Y.Z` tag on it and the release, with that section as its notes; it never
  moves a tag. `tests/release.sh` takes an optional tree
  to check. This repository's own process only: callers need no change.

- **The starter callers and README pin `@v0.5.0`** (at the time; `@v0.6.0` now), and `tests/release.sh` checks that they
  pin the newest release in this file. `v0.4.0` and `v0.5.0` shipped their starter pinning
  `@v0.3.0`: a caller copied from either should move its pins to `@v0.5.0`. Their
  `agent-ci-required.yml` could never start, since v0.3.0 has no `ci-required.yml`.

- **A missing Claude credential is said on the issue or PR** (#9). The scoper, builder, QA
  and CI fixer used to fail their first job with only an error in the run's log when neither
  `CLAUDE_CODE_OAUTH_TOKEN` nor `ANTHROPIC_API_KEY` was set (or both were). A new `setup` job
  now posts one "Not started" comment naming the secrets, as `github-actions[bot]`, and fails
  the run. It is said only to someone the stage would act for: a write-role labeller's
  `agent:build` is still refused as before, and a read-role label is still ignored. Callers
  need no change: each already grants `issues: write` and, where the stage comments on a PR,
  `pull-requests: write`. The `-wif` copies have no setup job.
  - **QA** without a credential used to fail `review` and then escalate: `publish` took
    `agent:qa` off, added `needs-human:blocked` and posted "QA stopped". Now `publish` is
    skipped, so `agent:qa` stays on the PR with the note beside it; once a secret is set,
    re-run the run's jobs. A write-role person's `agent:qa` is ignored as it should be,
    where before a missing credential let it escalate the PR.
  - **The CI fixer** checks the credential after its "branch moved on" and
    `needs-human:blocked` checks, so it still stays quiet on a PR a person owns.

## 0.5.0

- **The starter's `agent-cleanup.yml` and `agent-ci-required.yml` grant `contents: read`.**
  `cleanup.yml` and `ci-required.yml` declare it at their top level, and a called workflow
  that asks for more than its caller grants can't start: `agent-cleanup` ended in
  `startup_failure`, with no jobs, on handinloop/books. `tests/starter-permissions.sh`
  checks every starter caller against the workflow it calls.

**Upgrading callers:** add `contents: read` to `agent-cleanup.yml`'s `permissions:` (and to
`agent-ci-required.yml`'s, if you use it).

## 0.4.0

- **Before-1.0 items from #9:**
  - **`spec-pin` fails a PR whose head commit another open PR shares**, a fork's included,
    when either is an agent's branch in this repository: a commit's checks and statuses
    count for every PR at it, so a copy of an agent PR would inherit its green `spec / pin`
    and `agent-qa`. A closed copy's re-run passes.
  - **A re-added `agent:build` on finished work is refused**: on a closed issue, or while
    its PR is at `agent:qa`, `agent:revise` or `needs-human:review` with nothing blocked. To
    build again, add `needs-human:blocked` first.
  - **`ci-required.yml`** (optional, with a starter caller): one required status for
    path-filtered CI, set on `workflow_run` from every run of the listed workflows. A
    cancelled run that a later run of the same workflow superseded doesn't count.
  - **No `git` wrapper:** since #4 the only agents with `git` also have the build tools,
    so a wrapper would close nothing (`docs/architecture.md`, "What is left over").
- **The default `model` inputs move with releases** (#9). Today `claude-opus-5-5` for the
  scoper, builder, QA and Jira scoper, and `claude-sonnet-5-5` for the CI fixer. A release
  that changes one says so here; to keep a model across upgrades, set `model` in your
  callers.
- **Repository files** (#9): `.github/CODEOWNERS`, issue forms (bug, feature; blank issues
  off, security reports sent to private advisories) and a pull request template that asks
  about the gates and tokens a change touches.
- **Keyless Claude auth: workload identity federation** (#12). `scoper-wif.yml`,
  `builder-wif.yml`, `qa-wif.yml`, `ci-fixer-wif.yml` and `jira-scoper-wif.yml` are the
  agent workflows with no Claude secret: four federation inputs instead, and
  `id-token: write` on the agent job only. A reusable workflow can't make that permission
  conditional, so it lives in separate files that only callers choosing federation grant;
  the ordinary workflows are unchanged. The copies are generated by `scripts/gen-wif.py`,
  and `selftest` fails if one is out of date or edited by hand. Setting up:
  `docs/authentication.md`, Option 3.
  Read its warning first: the agent jobs' OIDC subject is the one a typical deploy role
  trusts, so trust cloud roles by environment or `job_workflow_ref`, not by branch.
- **The publish jobs' secret scan and the builder's transcript scrub catch JWTs** (a
  GitHub OIDC token an agent could read under federation), and the scrub any `sk-ant-`
  key.
- **`protected-paths` catches the builder App's pushes to a person's branch** (#6). The
  App's token can write to any branch, so a PR from a person's branch that it pushed to
  was judged as the person's. For a same-repository PR that changes a protected path, the
  check now reads the repository's activity log; if the builder App ever pushed to the
  branch, the PR needs `allow:risk-2` (on the PR, by an admin or maintainer). It fails
  closed while the log doesn't yet show the push that made the head. PRs that change no
  protected path don't read the log.
- **The CI fixer's budget can't be skipped** (#7). It counted `fix(ci):` commit subjects,
  which the agent writes. Each attempt is now the router App labelling the issue
  `agent:ci-fix`, counted since the last admin or maintainer's `Agent-Fix-Reset`: the
  builder App has no Issues permission, and label events can't be edited or deleted.

- **An approval in the same second as a push is refused** (#8): timestamps are to the
  second, so the push may have come after the `agent:build` label. Both are compared to
  the second, so a fractional one can't reorder them. Re-add the label.
- **The starter callers pin `@v0.3.0`**, the current release; `v0.3.0` itself shipped them
  pinning `@v0.2.0`. A caller copied from `v0.3.0` should move its pins to `@v0.3.0` (or
  this release, once tagged).
- **`selftest` runs every `tests/*.sh`**, so a new test can't be left out of CI.
- **A Jira move by someone outside the approver group ends green** (#8), with a note on
  the Jira issue, as a correct refusal should; only "can't tell who moved it" stays red.
- **Docs** (#8): the threat model no longer says agents can't read their environment
  (an allowed interpreter can), and "What is left over" says plainly that tool lists are
  not a sandbox. The builder's instructions point at the CI log file it is given.
  CONTRIBUTING runs `selftest`'s own commands and describes the pinned-tag releases.

**Upgrading callers:**

- **`agent-spec-pin.yml` grants `pull-requests: read`** (add it to the caller's
  `permissions:`). `spec-pin` lists the pull requests at the head commit; without the
  permission, a private repository's `spec / pin` fails on every pull request.
- **Run `scripts/create-labels.sh` again** for the new `agent:ci-fix` label; without it the
  CI fixer stops (red) before an attempt. A branch in flight starts with a fresh budget:
  its earlier `fix(ci):` commits no longer count. The CI fixer's route runs one at a time
  per branch, so two CI workflows failing on one commit can't both spend the same attempt.
- **To build an issue again once it's built**, re-add `agent:build` with
  `needs-human:blocked` still on; without it the build is refused as "already built".
- **Optionally**, add `agent-ci-required.yml` and require `ci-required` if your CI is
  path-filtered. Its starter caller pins this release, so take it from the release's tag.

## 0.3.0

- **The scoper's agent holds no write token and no shell** (#4). It reads the issue, whose
  comments anyone may write, so it now gets a read-only `GITHUB_TOKEN`, no Bash, and one
  output file, `.agent-out/spec.md`. The publish job, which runs no agent code, commits the
  spec to `agent/issue-<n>` with the builder App token (through the contents API, so the
  commit is the App's) and opens the draft PR. A re-scope gets the earlier spec as an
  input, and an unchanged spec is a quiet run.
- **The builder no longer has `gh pr view`** (#4), which would let it read PR comments
  anyone may write. It updates its PR with `gh pr edit agent/issue-<n>`. This narrows the
  default only: `Bash(git:*)` and the build tools can still run `gh`.
- **A QA pass with `protected-paths` or `spec / pin` failing stops at a person** (#5),
  instead of starting a revise round with nothing to fix. The comment names each failing
  check and what clears it (`allow:risk-2` for `protected-paths`, a new approval for
  `spec / pin`), and `agent-qa` is set to failure. Other failing checks, and a `changes
  needed` verdict, still go to `agent:revise`.
- **QA polls the required checks itself, leaving out `agent-qa`**, instead of
  `gh pr checks --watch`. A QA run asked for again on the same commit no longer counts its
  own earlier `agent-qa` failure. A check still pending after 25 minutes counts as stuck, and
  goes to a person like a failing `protected-paths`.
- `merge-main` lints the merged workflows that differ from the default branch's, where a
  textual merge could combine a workflow change already on the branch with the default
  branch's into something broken; its commit records the merged commit as `Merged-Main`.
- `apply-patch` says when a patch is already on the branch (it was refused as "doesn't
  apply"), and refuses one that changes nothing (the commit step failed red).
- `apply-patch` and `merge-main` name the default branch as `refs/remotes/origin/<branch>`,
  so a tag named `origin/<branch>` can't stand in for it.
- The starter callers pin `@v0.2.0`: there is no moving `@v0` tag. Pin a release tag
  (or its commit SHA) and read this file before moving to a newer one.

**Upgrading callers:** replace your `.claude/agents/scoper.md` with the starter's. The old
one tells the scoper to read the issue with `gh` and push a branch, which it can no longer
do. The caller workflows need no change.

## 0.2.0

Lessons from running the pipeline on real issues: fewer hand steps around workflow
files, a merge gate that says what it is approving, and stops that say why.

- **`apply-patch` and `merge-main` labels** (`apply-patch.yml`, optional): an admin or
  maintainer lands the builder's proposed workflow change, or merges the default branch
  into an agent branch when the builder's own merge is refused for touching workflows.
  Uses a new pusher App (Contents and Workflows) whose key lives in an `agent-push`
  environment. Refusals are a comment and a green run.
- **The workflow-changes diff is its own comment on the PR**, fenced with more backticks
  than any run in the diff, so a Markdown code block in the diff's context can't cut it
  short.
- **The merge gate states the PR's size** (in all and outside the spec folder, flagging
  more than `size-threshold` added lines) **and the protected paths it changes.**
- **`needs-human:review` counts only from the router App or an admin or maintainer**;
  from anyone else, the builder App included, it is removed with a comment.
- **Stalled-item reminders** also cover a stage label left behind by a run that died,
  and an agent PR that lost every pipeline label.
- **A run that lost its runner or hit its time limit says so**, quoting GitHub's
  annotation, instead of "read the run's log".
- **Agent rules:** a session never adds approval or gate labels; a check that SKIPs is not
  a pass; the scoper names only paths that exist and sizes the build for the merge gate.
- **Tests:** routing steps run offline against a stub `gh` (`tests/lib/`).

**Upgrading callers:** `agent-builder.yml` and `agent-ci-fixer.yml` add `checks: read`;
`agent-scoper.yml` adds `actions: read` and `checks: read` (a reusable workflow can't ask
for more than its caller grants, so a caller without them fails to start).
`agent-gate-handoff.yml` passes `router-app-slug`. New: `agent-apply-patch.yml` and the
`apply-patch` and `merge-main` labels (`scripts/create-labels.sh`).

## 0.1.0 (unreleased dry-run preview)

First version, built from the agentic issue-loop runbook.

- Reusable workflows: `scoper`, `builder` (with revise rounds), `qa`, `ci-fixer`,
  `risk-tier` (tier, size and the `protected-paths` check), `spec-pin`, `gate-handoff`,
  `cleanup`, and `jira-scoper`.
- Authentication with a Claude subscription token (`CLAUDE_CODE_OAUTH_TOKEN`, e.g. a Team
  seat) or a Claude Platform API key (`ANTHROPIC_API_KEY`): exactly one.
- The QA verdict is also a required commit status, `agent-qa`, set on the exact commit QA
  reviewed.
- Starter kit: caller workflows, agent instructions, guard hook, path lists, labels, and
  a `CLAUDE.md` block.
- Docs: setup, authentication, architecture and threat model, Jira, and a generated
  inputs reference.
