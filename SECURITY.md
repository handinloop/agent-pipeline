# Security policy

This project runs AI agents with write access to repositories, so we treat reports about
it seriously.

## Reporting a vulnerability

Please **don't open a public issue**. Use GitHub's private vulnerability reporting:
**Security → Report a vulnerability** on this repository. Include the workflow and job,
what an attacker controls (issue text, a PR, a fork, a label, a Jira field), and what they
gain.

We aim to acknowledge reports within 3 working days and to agree a disclosure date with you.

## Scope

In scope: the reusable workflows, the scripts, and the starter kit's defaults, including
ways to:

- make a route or publish job trust something an agent or outsider wrote;
- start an agent, approve a spec, or pass a gate without the required role;
- get a credential, or the builder App's write access, outside the job meant to hold it;
- change protected paths, the spec, or workflows without the check catching it.

Out of scope: weaknesses in GitHub, Claude Code or `claude-code-action` themselves (report
those upstream), and settings a repository chose against docs/setup.md.

## Supported versions

Only the latest `v0` release receives fixes while the project is pre-1.0.
