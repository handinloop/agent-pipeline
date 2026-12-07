# Reference: inputs and secrets

Generated from `.github/workflows/*.yml` by `scripts/gen-reference.py`; don't edit by hand.

## `apply-patch.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `pusher-app-client-id` | string | no |  | Client ID of the pusher GitHub App (Contents and Workflows write; nothing else). Empty refuses every request with a setup note. |
| `environment` | string | no | `agent-push` | GitHub environment that holds AGENT_PUSHER_PRIVATE_KEY. Limit its deployment branches to the default branch. |
| `actionlint-version` | string | no | `1.7.12` | actionlint version to check the patched or merged workflow files with before pushing (linux amd64 release). Empty to skip. |
| `actionlint-sha256` | string | no | `8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8` | sha256 of that version's actionlint_<version>_linux_amd64.tar.gz; the download is refused if it differs. |

| Secret | Required | Description |
| --- | --- | --- |
| `AGENT_PUSHER_PRIVATE_KEY` | no | Private key of the pusher GitHub App, as a secret of the environment above. |

## `builder-wif.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `anthropic-federation-rule-id` | string | yes |  | Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console. |
| `anthropic-organization-id` | string | yes |  | Anthropic organization ID (a UUID) the federation rule belongs to. |
| `anthropic-service-account-id` | string | yes |  | Anthropic service account ID (svac_…) the agent runs as. |
| `anthropic-workspace-id` | string | no |  | Anthropic workspace ID. Optional when the federation rule targets a single workspace. |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `router-app-slug` | string | yes |  | The router App's slug; bot-applied labels count only from <slug>[bot]. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `150` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `60` | Time limit for the agent job. At most 60, the lifetime of the App token. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `setup-command` | string | no |  | Command run before the agent, e.g. "make agent-setup". Empty for none. |
| `build-tools` | string | no | `Bash(make:*),Bash(npm:*),Bash(npx:*),Bash(node:*),Bash(go:*),Bash(python3:*)` | Extra --allowedTools entries for your stack, comma-separated. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |

## `builder.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `router-app-slug` | string | yes |  | The router App's slug; bot-applied labels count only from <slug>[bot]. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `150` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `60` | Time limit for the agent job. At most 60, the lifetime of the App token. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `setup-command` | string | no |  | Command run before the agent, e.g. "make agent-setup". Empty for none. |
| `build-tools` | string | no | `Bash(make:*),Bash(npm:*),Bash(npx:*),Bash(node:*),Bash(go:*),Bash(python3:*)` | Extra --allowedTools entries for your stack, comma-separated. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Claude subscription token from `claude setup-token`. Set this or ANTHROPIC_API_KEY, not both. |
| `ANTHROPIC_API_KEY` | no | Claude Platform API key. Set this or CLAUDE_CODE_OAUTH_TOKEN, not both. |

## `ci-fixer-wif.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `anthropic-federation-rule-id` | string | yes |  | Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console. |
| `anthropic-organization-id` | string | yes |  | Anthropic organization ID (a UUID) the federation rule belongs to. |
| `anthropic-service-account-id` | string | yes |  | Anthropic service account ID (svac_…) the agent runs as. |
| `anthropic-workspace-id` | string | no |  | Anthropic workspace ID. Optional when the federation rule targets a single workspace. |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-sonnet-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `40` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `30` | Time limit for the agent job. |
| `setup-command` | string | no |  | Command run before the agent, e.g. "make agent-setup". Empty for none. |
| `build-tools` | string | no | `Bash(make:*),Bash(npm:*),Bash(npx:*),Bash(node:*),Bash(go:*),Bash(python3:*)` | Extra --allowedTools entries for your stack, comma-separated. |
| `max-attempts` | number | no | `3` | CI fix attempts per issue (the router App's agent:ci-fix labels on it, since the last Agent-Fix-Reset) before a person takes over. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |

## `ci-fixer.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-sonnet-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `40` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `30` | Time limit for the agent job. |
| `setup-command` | string | no |  | Command run before the agent, e.g. "make agent-setup". Empty for none. |
| `build-tools` | string | no | `Bash(make:*),Bash(npm:*),Bash(npx:*),Bash(node:*),Bash(go:*),Bash(python3:*)` | Extra --allowedTools entries for your stack, comma-separated. |
| `max-attempts` | number | no | `3` | CI fix attempts per issue (the router App's agent:ci-fix labels on it, since the last Agent-Fix-Reset) before a person takes over. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Claude subscription token from `claude setup-token`. Set this or ANTHROPIC_API_KEY, not both. |
| `ANTHROPIC_API_KEY` | no | Claude Platform API key. Set this or CLAUDE_CODE_OAUTH_TOKEN, not both. |

## `ci-required.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `workflows` | string | yes |  | JSON array of your CI workflows' names (their `name:`), the same as the caller's `workflow_run.workflows`, e.g. '["ci", "lint"]'. |
| `context` | string | no | `ci-required` | The commit status to set; make it the required check. |

## `cleanup.yml`

No inputs or secrets.

## `gate-handoff.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `owner` | string | no |  | GitHub user to assign at each gate. Empty to use the owner of `*` in .github/CODEOWNERS. |
| `stall-hours` | number | no | `48` | Hours an item may stall before a reminder. |
| `router-app-slug` | string | no |  | The router App's slug. needs-human:review counts only from <slug>[bot] or an admin or maintainer. Empty skips that check (not recommended). |
| `risk2-paths-file` | string | no | `.claude/risk2-paths.txt` | Path list for risk:2 (protected), read from the default branch, for the merge gate's protected-paths line. |
| `size-threshold` | number | no | `400` | Added lines (outside spec-dir) above which the merge gate says the PR is too big to read closely. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. Left out of the merge gate's size. |

## `jira-scoper-wif.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `anthropic-federation-rule-id` | string | yes |  | Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console. |
| `anthropic-organization-id` | string | yes |  | Anthropic organization ID (a UUID) the federation rule belongs to. |
| `anthropic-service-account-id` | string | yes |  | Anthropic service account ID (svac_…) the agent runs as. |
| `anthropic-workspace-id` | string | no |  | Anthropic workspace ID. Optional when the federation rule targets a single workspace. |
| `jira-base` | string | yes |  | Jira site URL, e.g. https://acme.atlassian.net |
| `approver-group` | string | yes |  | Jira group whose members may start scoping, e.g. agent-approvers. |
| `spec-field` | string | yes |  | ID of the Agent Spec custom field, e.g. customfield_10123. |
| `transition-spec-review` | string | yes |  | Jira transition ID into Spec Review. |
| `transition-clarify` | string | yes |  | Jira transition ID into Needs Clarification. |
| `transition-blocked` | string | yes |  | Jira transition ID into Blocked. |
| `scoping-status` | string | no | `Scoping (Agent)` | Jira status that means "scope this issue". |
| `allowed-bots` | string | no |  | Bot logins (without [bot]) allowed to send the dispatch, e.g. a relay App's slug. Empty for none. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `30` | Turn limit for one agent run. |
| `max-spec-lines` | number | no | `400` | A spec estimating more changed lines than this goes back for splitting. |

| Secret | Required | Description |
| --- | --- | --- |
| `JIRA_USER` | yes | Email of the Jira service account. |
| `JIRA_TOKEN` | yes | API token of the Jira service account. |

## `jira-scoper.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `jira-base` | string | yes |  | Jira site URL, e.g. https://acme.atlassian.net |
| `approver-group` | string | yes |  | Jira group whose members may start scoping, e.g. agent-approvers. |
| `spec-field` | string | yes |  | ID of the Agent Spec custom field, e.g. customfield_10123. |
| `transition-spec-review` | string | yes |  | Jira transition ID into Spec Review. |
| `transition-clarify` | string | yes |  | Jira transition ID into Needs Clarification. |
| `transition-blocked` | string | yes |  | Jira transition ID into Blocked. |
| `scoping-status` | string | no | `Scoping (Agent)` | Jira status that means "scope this issue". |
| `allowed-bots` | string | no |  | Bot logins (without [bot]) allowed to send the dispatch, e.g. a relay App's slug. Empty for none. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `30` | Turn limit for one agent run. |
| `max-spec-lines` | number | no | `400` | A spec estimating more changed lines than this goes back for splitting. |

| Secret | Required | Description |
| --- | --- | --- |
| `JIRA_USER` | yes | Email of the Jira service account. |
| `JIRA_TOKEN` | yes | API token of the Jira service account. |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Claude subscription token from `claude setup-token`. Set this or ANTHROPIC_API_KEY, not both. |
| `ANTHROPIC_API_KEY` | no | Claude Platform API key. Set this or CLAUDE_CODE_OAUTH_TOKEN, not both. |

## `qa-wif.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `anthropic-federation-rule-id` | string | yes |  | Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console. |
| `anthropic-organization-id` | string | yes |  | Anthropic organization ID (a UUID) the federation rule belongs to. |
| `anthropic-service-account-id` | string | yes |  | Anthropic service account ID (svac_…) the agent runs as. |
| `anthropic-workspace-id` | string | no |  | Anthropic workspace ID. Optional when the federation rule targets a single workspace. |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `router-app-slug` | string | yes |  | The router App's slug; bot-applied labels count only from <slug>[bot]. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `60` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `30` | Time limit for the agent job. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `e2e-workflow` | string | no |  | File name of a workflow whose run for the reviewed commit gives QA its evidence (artifacts), e.g. e2e.yml. Empty for none. |
| `e2e-wait-minutes` | number | no | `10` | How long QA waits for that run to finish before reviewing without it. It comes out of timeout-minutes, and is capped to leave the agent 20 of them. |
| `max-rounds` | number | no | `3` | QA rounds since the last Agent-Fix-Reset before the PR goes to a person instead of back to the builder. |

| Secret | Required | Description |
| --- | --- | --- |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |

## `qa.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `router-app-slug` | string | yes |  | The router App's slug; bot-applied labels count only from <slug>[bot]. |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `60` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `30` | Time limit for the agent job. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `e2e-workflow` | string | no |  | File name of a workflow whose run for the reviewed commit gives QA its evidence (artifacts), e.g. e2e.yml. Empty for none. |
| `e2e-wait-minutes` | number | no | `10` | How long QA waits for that run to finish before reviewing without it. It comes out of timeout-minutes, and is capped to leave the agent 20 of them. |
| `max-rounds` | number | no | `3` | QA rounds since the last Agent-Fix-Reset before the PR goes to a person instead of back to the builder. |

| Secret | Required | Description |
| --- | --- | --- |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Claude subscription token from `claude setup-token`. Set this or ANTHROPIC_API_KEY, not both. |
| `ANTHROPIC_API_KEY` | no | Claude Platform API key. Set this or CLAUDE_CODE_OAUTH_TOKEN, not both. |

## `risk-tier.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `builder-app-slug` | string | yes |  | The builder App's slug; its bot login is <slug>[bot]. |
| `risk0-paths-file` | string | no | `.claude/risk0-paths.txt` | Path list for risk:0 (docs and tests), read from the default branch. |
| `risk2-paths-file` | string | no | `.claude/risk2-paths.txt` | Path list for risk:2 (protected), read from the default branch. |
| `size-threshold` | number | no | `400` | Added lines above which a PR is labelled size:large. |
| `jira-base` | string | no |  | Jira site URL, e.g. https://acme.atlassian.net. Only for agent/jira-<KEY> branches. |

| Secret | Required | Description |
| --- | --- | --- |
| `JIRA_USER` | no | Email of the Jira service account. |
| `JIRA_TOKEN` | no | API token of the Jira service account. |

## `scoper-wif.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `anthropic-federation-rule-id` | string | yes |  | Anthropic workload identity federation rule ID (fdrl_…), from the Claude Console. |
| `anthropic-organization-id` | string | yes |  | Anthropic organization ID (a UUID) the federation rule belongs to. |
| `anthropic-service-account-id` | string | yes |  | Anthropic service account ID (svac_…) the agent runs as. |
| `anthropic-workspace-id` | string | no |  | Anthropic workspace ID. Optional when the federation rule targets a single workspace. |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `40` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `20` | Time limit for the agent job. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `max-spec-lines` | number | no | `400` | A spec estimating more changed lines than this goes back for splitting. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |

## `scoper.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `builder-app-client-id` | string | yes |  | Client ID of the builder GitHub App (Contents and Pull requests write; no Issues, no Workflows). |
| `router-app-client-id` | string | yes |  | Client ID of the router GitHub App (Issues and Pull requests write). |
| `runs-on` | string | no | `"ubuntu-latest"` | JSON for the agent job's runs-on, e.g. '"ubuntu-latest"' or '["self-hosted","agent"]'. Only the agent job; read docs/setup.md step 10 before pointing it at a runner pool of your own. |
| `model` | string | no | `claude-opus-5-5` | Claude model for the agent. |
| `max-turns` | number | no | `40` | Turn limit for one agent run. |
| `timeout-minutes` | number | no | `20` | Time limit for the agent job. |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
| `max-spec-lines` | number | no | `400` | A spec estimating more changed lines than this goes back for splitting. |

| Secret | Required | Description |
| --- | --- | --- |
| `BUILDER_APP_PRIVATE_KEY` | no | Private key of the builder GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `ROUTER_APP_PRIVATE_KEY` | no | Private key of the router GitHub App. Needed; not declared required, so that when it is missing the workflow says so on the issue or PR instead of failing before any job runs. |
| `CLAUDE_CODE_OAUTH_TOKEN` | no | Claude subscription token from `claude setup-token`. Set this or ANTHROPIC_API_KEY, not both. |
| `ANTHROPIC_API_KEY` | no | Claude Platform API key. Set this or CLAUDE_CODE_OAUTH_TOKEN, not both. |

## `spec-pin.yml`

| Input | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `spec-dir` | string | no | `docs/specs` | Folder that holds the specs, without a trailing slash. |
