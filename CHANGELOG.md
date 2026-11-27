# Changelog

## Unreleased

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

**Upgrading callers:** run `scripts/create-labels.sh` again for the new `agent:ci-fix`
label; without it the CI fixer stops (red) before an attempt. No caller changes. A
branch in flight starts with a fresh budget: its earlier `fix(ci):` commits no longer
count. The CI fixer's route runs one at a time per branch, so two CI workflows failing
on one commit can't both spend the same attempt.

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
