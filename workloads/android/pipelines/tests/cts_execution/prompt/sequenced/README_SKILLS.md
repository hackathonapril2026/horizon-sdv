# CTS execution: prompts and skills (one YAML)

## Prompt vs skill

- **Prompt = task.** The prompt file is the *task* for this run: the short invocation (e.g. "Run triage on the test results in /test-results"). Keep it to one line; it is sent as the user message.
- **Skill = instruction.** The skill (in `skills.yaml`) is the *instruction*: how to do it. It defines role, procedure (steps to follow), rules, and output format—no "Task:" headings; use "Procedure:" or "Steps" in the skill so the prompt remains the only "task."

## Current setup

- **skills.yaml** defines the three skills (triage-cts, rca-cts, fix-cts) with full `system_instructions`. Single source of truth for behavior.
- **Prompts** are one-line tasks only (e.g. "Run triage… Follow your skill instructions."). No duplication of skill content.
- The Gemini scripts convert skills.yaml to `.gemini/skills/*/SKILL.md` at run time.

## How skills are loaded

The **Gemini AI stage** (via `gemini_initialise.sh`): if `GEMINI_SKILLS_YAML` is set to a file path, or if `skills.yaml` is found next to the prompt path, it runs `gemini_skills_from_yaml.py` to write `.gemini/skills/<name>/SKILL.md` from the YAML (requires Python and PyYAML).

**CTS execution** (prompt path set to `.../sequenced/`): the script finds `skills.yaml` in that dir and converts it. No extra parameters needed.

**Gemini AI Assistant** (uploaded prompts): set **`GEMINI_SKILLS_YAML`** to the path of the skills YAML, e.g. `${WORKSPACE}/workloads/android/pipelines/tests/cts_execution/prompt/sequenced/skills.yaml`.

## Reference

- Agent Skills: https://geminicli.com/docs/cli/skills/
- Creating skills: https://geminicli.com/docs/cli/creating-skills/
