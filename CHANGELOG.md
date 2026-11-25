# Changelog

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
