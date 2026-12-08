# AI guidance

Shared guidance for people using AI coding tools on this repository, and for the agents themselves. It starts small on purpose and will grow as the team agrees more.

## What you share with an AI tool

Anything you type, paste or attach in an AI tool is sent to the company that runs it. It never passes through git or CI, so nothing in this repository can check it.

- Keep secrets, credentials, production data and personal data out of prompts, pasted logs, screenshots and attached files.
- Existing security and data-handling rules apply to AI tools as they do to any other third-party service.
- Which tools the team may use, and for what, will be set out in the working agreement listed under [Planned](#planned).

## What's here

| File | Purpose |
|:--|:--|
| [/AGENTS.md](/AGENTS.md) | Entry point for every agent: the service, commands, conventions and limits |
| [/CLAUDE.md](/CLAUDE.md) | Points Claude Code at `AGENTS.md` |
| [review-checklist.md](review-checklist.md) | What to check when reviewing a change, and how to report it |
| [known-traps.md](known-traps.md) | Parts of the service that have caught developers out |
| [/.claude/settings.json](/.claude/settings.json) | Registers the two hooks below and denies Claude Code access to secret files |
| [/bin/agent-shell-guard](/bin/agent-shell-guard) | Hook that blocks commands against shared environments |
| [/bin/agent-lint-hook](/bin/agent-lint-hook) | Hook that runs RuboCop on each Ruby file an agent edits |
| [/.cursorignore](/.cursorignore) | Keeps the same secret files away from Cursor's agent |

## How it's organised

- **Checks before prose.** A rule that a tool can enforce belongs in CI, a hook or a deny rule. Prose is for what needs judgement.
- **One source for each rule.** Project rules live in `AGENTS.md` and this folder. Tool-specific files only point to them, so they can't drift apart.
- **Project rules only.** Personal workflows, preferences and credentials stay in each person's own tool settings.
- **Nothing restricted.** This repository is public. Don't add secrets, internal URLs, or details of systems that AI tools must not access.
- **Human docs first.** The guides in `/guides` are written for people. These files point agents to them rather than repeating them.

## What the tools enforce

Some rules in `AGENTS.md` are backed by settings, so they don't depend on an agent remembering them.

- **Shared environments.** `bin/agent-shell-guard` runs before every shell command. It blocks `make` targets for QA, staging, sandbox and production, the `make` targets that print or edit secrets, `terraform`, `az`, `kubectl` and `bin/konduit.sh`, and tells the agent to stop and ask a person.
- **Secret files.** Claude Code is denied access to `.env` files, `config/master.key`, local settings files, `.pem` files and secret `.tfvars` files. `.cursorignore` lists the same files for Cursor.
- **RuboCop.** `bin/agent-lint-hook` runs RuboCop on each Ruby file after an agent edits it and gives the agent any offences to fix.
- **Data files.** `.gitignore` ignores CSV, spreadsheet and database dump files outside `/csv` and `/spec/fixtures`, so `git add` doesn't pick up an export left in the working tree. GitHub push protection also rejects pushes that contain recognised secrets. Both apply to every person and tool.

Both hooks are registered once, in `.claude/settings.json`. Cursor loads Claude Code hooks when its third-party imports setting is on, which is the default. Other tools have no hooks yet, so for the first three rules they rely on `AGENTS.md` as written.

These settings catch accidents. The security boundary is still the access and credentials each person holds, because an agent can reach whatever the person running it can reach.

To change what is blocked, edit the list in `bin/agent-shell-guard`. For secret files, change the `Read` rules in `.claude/settings.json` and `.cursorignore` together.

## Planned

Not started yet. Each will be added once the team has agreed it.

- [ ] Working agreement: how the team uses AI tools and who is responsible for what
- [ ] More security boundaries once agreed, such as which tools are approved and what else AI tools may not access
- [ ] Maintenance workflow and definition of done for agent-assisted changes
- [ ] Checklists for changes that often go wrong: adding a table or column, changing the public API, cycle-dependent changes, data scripts
- [ ] A debugging guide pointing to the right logs, dashboards and tools, written alongside the runbooks
- [ ] Enforcement for tools other than Claude Code and Cursor, and any agreed MCP servers
- [ ] A few representative maintenance tasks used to check that this guidance actually helps

## Changing this guidance

Change it through a normal pull request. Keep `AGENTS.md` short and move detail into this folder or the guides. When a review finds that the code has moved on from what's written here, fix the docs in a separate change.
