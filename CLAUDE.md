# HapticLang — Claude Code

@AGENTS.md

- Current build brief: `MASTER_PROMPT.md`. Design reference: `design/reference/`.
- Keep `BUILD_STATUS.md` current once implementation begins (features, verify commands/devices, open issues, next objective).

## Claude Code setup
- ECC (affaan-m/ECC @ 4adeee6) is installed project-locally in `.claude/` — Developer profile with the hook runtime enabled. Install record: `.claude/ecc/install-state.json`.
- Project specialists (read-only, mirror `.codex/agents/`): `explorer`, `reviewer`, `docs-researcher`. ECC's own agents (e.g. `code-reviewer`, `build-error-resolver`, `planner`) are also available.
- The main session owns implementation and reviews subagent findings. Subagent limits: max 6 concurrent, no nesting (`.claude/settings.json` env).

Follow the GitHub update instructions in AGENTS.md for each completed change. The installed ECC Developer profile and its machine-specific hook settings live on the original laptop. Fresh clones include the project specialists and setup guidance.
