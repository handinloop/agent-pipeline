# Working with Jira

There are two ways to use the pipeline with Jira:

- **Jira as the planning layer, GitHub as the pipeline.** Keep the GitHub flow as it is
  and link work items to issues. Simplest, and every stage works today.
- **Jira as the system of record for scoping.** Jira Automation starts the scoper, and the
  spec lands in a Jira field for review. Scoping only for now (see "What's not built yet").

Whichever you choose, pick **one** system to hold the state. When Jira holds it, agents
start from Jira transitions only, never from GitHub labels.

## Option A: plan in Jira, run on GitHub

1. Connect Jira and GitHub with the **GitHub for Jira** app, so branches, commits and PRs
   that mention a key (`PROJ-123`) show on the work item.
2. For each work item that should go through the pipeline, open a GitHub issue whose title
   starts with the key, for example `PROJ-123 Add CSV export`.
3. Run the GitHub flow on that issue (`agent:scoping` → `agent:build` → QA → merge). The
   PR's `Closes #<n>` closes the GitHub issue; Jira shows the linked development work.

## Option B: scope from Jira

### Statuses

| Jira status | GitHub equivalent | Moved by |
| --- | --- | --- |
| Scoping (Agent) | `agent:scoping` | a member of `Agent Approvers` only (transition condition), which fires the dispatch |
| Needs Clarification | `needs-human:clarify` | the workflow: open questions, or a spec too big to build in one go |
| Spec Review | `needs-human:spec-approval` | the workflow, after the scoper |
| Blocked | `needs-human:blocked` | the workflow, when a run fails, goes quiet or produces a secret-like string |

### Jira setup

1. **Project role and group.** Create a project role `Agent Approvers` and a group
   (for example `agent-approvers`) with the people who may start agent work.
2. **Workflow.** Add the statuses above. Put a condition on the transition into
   Scoping (Agent) that restricts it to `Agent Approvers`. Make **Blocked** reachable from
   Scoping (Agent), or the failure path silently does nothing.
3. **Service account.** A dedicated Atlassian account with an API token, access to the
   agent projects only, and the **Browse users and groups** permission (the workflow checks
   who moved the issue). It is not in `Agent Approvers`, and its transitions are limited to
   Needs Clarification, Spec Review and Blocked.
4. **Agent Spec field.** A paragraph (multi-line) custom field, editable by people. It holds
   the canonical spec. Note its ID (`customfield_NNNNN`).
5. **Transition IDs.** Look them up once:

   ```bash
   curl -su "$JIRA_USER:$JIRA_TOKEN" "$JIRA_BASE/rest/api/3/issue/PROJ-1/transitions" | jq '.transitions[] | {id, name}'
   ```

### Jira Automation rule

- **Trigger:** Issue transitioned to "Scoping (Agent)".
- **Conditions:** the initiator is not the service account. In the rule details, turn off
  triggering by other rules, so automated transitions never fire a dispatch.
- **Action:** Send web request: `POST https://api.github.com/repos/<owner>/<repo>/dispatches`
  - Headers: `Accept: application/vnd.github+json`, `Authorization: Bearer <token>`
  - Body:

    ```json
    { "event_type": "jira-agent", "client_payload": { "key": "{{issue.key}}" } }
    ```

The token needs permission to create a `repository_dispatch` event, which for a
fine-grained personal access token means Contents write on that one repository. That
same permission can push, and Jira Automation admins can read the token. Prefer a small
relay (for example a serverless function) that holds a GitHub App token and can only
send this one dispatch, and rotate whichever token you use. A relay App's dispatches
arrive as `<relay-slug>[bot]`: pass that slug in `jira-scoper.yml`'s `allowed-bots` input.

### GitHub setup

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `JIRA_USER` | the service account's email |
| Secret | `JIRA_TOKEN` | its API token |
| Variable | `JIRA_BASE` | `https://<site>.atlassian.net` |
| Variable | `JIRA_APPROVER_GROUP` | `agent-approvers` |
| Variable | `JIRA_SPEC_FIELD` | `customfield_NNNNN` |
| Variable | `JIRA_T_SPEC_REVIEW`, `JIRA_T_CLARIFY`, `JIRA_T_BLOCKED` | the transition IDs |

Plus the Claude credential ([authentication.md](authentication.md)). Keep
`starter/.github/workflows/agent-jira.yml` in your repository.

### How a run goes

1. **route** (no agent code) re-reads the issue from Jira: the dispatch payload is not
   trusted. It checks the status, then reads the paginated changelog to confirm the last
   move into Scoping (Agent) was made by a member of the approver group. It passes on
   only the summary and description. A move by anyone else is refused: a note on the
   issue, a green run, and the issue left where it is for a person to move back.
2. **scope** runs the agent with **no Jira credentials** and a read-only GitHub token. It
   may write only `.agent-out/spec.md`.
3. **publish** (no agent code) refuses to post a spec containing the Jira token or a
   secret-like string, writes the spec into the Agent Spec field as one markdown code
   block, stores a hash of it in the `agent-spec` entity property (so you can measure
   specs approved without edits), posts a short notice, and transitions the issue.

### What's not built yet

The build path from Jira (Ready for Build → builder) isn't written. Until it is, build
approved Jira specs through option A: open the GitHub issue, paste the approved spec
into `docs/specs/issue-<n>.md` on `agent/issue-<n>`, and continue from `agent:build`.

When the build path is written, it will use branches named `agent/jira-<KEY>`. The
`protected-paths` check already understands them: it reads the `allow-risk-2` label from
the Jira issue (pass the `jira-base` input and the Jira secrets to `risk-tier.yml`).
Branches of any other agent shape fail closed. Anyone who can edit a Jira issue's labels
can add `allow-risk-2`, so restrict label editing in the project before relying on it.

## Jira in interactive Claude Code sessions

Developers can connect Jira to their own Claude Code through Atlassian's MCP server and
run the agents by hand ("use the scoper agent on PROJ-123"):

```bash
claude mcp add --transport http atlassian https://mcp.atlassian.com/v2/mcp
```

Use the v2 endpoint: the v1 endpoint is deprecated and goes away on 1 March 2027. A
person's own session pushes as them, and the PR still has to pass `spec-pin` and
`protected-paths`. Approving a spec still needs a person with the admin or maintain role.
CI runs use plain REST calls instead of MCP, because they are deterministic and easy to audit.
