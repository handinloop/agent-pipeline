# Changelog

## Unreleased

- `merge-main` lints the merged workflows that differ from the default branch's, where a
  textual merge could combine a workflow change already on the branch with the default
  branch's into something broken; its commit records the merged commit as `Merged-Main`.
- `apply-patch` says when a patch is already on the branch (it was refused as "doesn't
  apply"), and refuses one that changes nothing (the commit step failed red).
- `apply-patch` and `merge-main` name the default branch as `refs/remotes/origin/<branch>`,
  so a tag named `origin/<branch>` can't stand in for it.

- The starter callers pin `@v0.2.0`: there is no moving `@v0` tag. Pin a release tag
  (or its commit SHA) and read this file before moving to a newer one.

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
