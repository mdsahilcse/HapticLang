# Claude Code Setup for HapticLang

Start Claude Code in the HapticLang workspace. Paste the setup message, wait for the configuration check, and then paste the build kickoff message.

```sh
cd "$HOME/Documents/Codex/HapticLang"
claude
```

## Setup Message to Paste

```text
Configure Claude Code for HapticLang in this folder. First verify that the
current working directory is the HapticLang project and read AGENTS.md and
.codex/config.toml plus the three .codex/agents/*.toml files. Translate the
ECC-derived workflow into Claude Code project settings. Keep the Codex
files in place and confine changes to this project.

Create or carefully merge a root CLAUDE.md that imports @AGENTS.md and
points to MASTER_PROMPT.md as the current build brief. Preserve any existing
project instructions that apply.

Merge these two string-valued entries into the existing env object in
.claude/settings.json. Keep other project keys and permissions intact.

CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS = "6"
CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH = "1"

Create these three project-local subagent files under .claude/agents/ using
valid YAML frontmatter with name, description, tools, model, and effort.
Each agent should have a clear role prompt based on its Codex counterpart.

- explorer.md. Name explorer, model sonnet, effort medium. Allow only Read,
  Glob, Grep. Trace the real execution path and cite files and symbols.
- reviewer.md. Name reviewer, model sonnet, effort high. Allow only Read,
  Glob, Grep. Lead with correctness, security, regressions, and missing tests.
- docs-researcher.md. Name docs-researcher, model sonnet, effort medium.
  Allow only Read, Glob, Grep, WebSearch, WebFetch. Verify APIs and version
  claims from primary documentation and cite exactly what supports them.

These are read-only specialists. Use explicit tool allowlists. Keep current
permission prompts and any managed restrictions. Keep this setup local to
HapticLang and use project files in place of a user-wide ECC installation.
The main session owns implementation and reviews subagent findings.

Validate settings JSON and run `claude plugin validate --strict .claude/agents`
from the project root if supported by the installed CLI. If a model alias,
effort field, tool, or environment setting is unsupported, use a documented
equivalent where available and report the effective value or the gap.
Tell me which files changed and which checks passed. Finish this setup task
after verification so I can start the build in a fresh session.
```

The `sonnet` aliases are Claude equivalents chosen to preserve the intended medium and high effort levels on the installed Claude Code version. The concurrency setting governs new subagents started by the Agent tool. Claude documents exceptions for certain manual or alternate delegation modes. [Agent configuration](https://code.claude.com/docs/en/sub-agents#frontmatter-reference) · [Environment settings](https://code.claude.com/docs/en/env-vars) · [Model settings](https://code.claude.com/docs/en/model-config)

## Build Kickoff Message to Paste

After setup, start a fresh Claude Code session from the same folder and paste this message.

```text
Read AGENTS.md, CLAUDE.md, and MASTER_PROMPT.md in this HapticLang folder.
Use MASTER_PROMPT.md as the implementation brief. Use the design reference
in design/reference/ for the pulse timeline and visual style.

First verify that the project instructions loaded and use the explorer
agent to report the title of AGENTS.md as a read-only smoke check. Then
inspect the available toolchains and connected hardware, start implementing
the Android and iOS phone apps, and continue through the build
order in the brief. Keep BUILD_STATUS.md current so Codex and I can review
the design, real screenshots, hardware results, and the next milestone.
```

## Fresh clones

The original laptop has the ECC Developer profile installed locally from [ECC revision 4adeee6](https://github.com/affaan-m/ECC/tree/4adeee6732a12d1540f49a4d50a38ce8c97f9a53). The repository tracks the project-specific Codex configuration and both sets of specialist definitions. To reproduce the full Claude environment on another machine, install that ECC Developer profile in the project, preserve these specialist files, and follow the project configuration above. The mobile app builds independently of ECC.
