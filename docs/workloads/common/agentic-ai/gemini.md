# Gemini CLI integration

Scripts and environment for running the [Gemini CLI](https://geminicli.com/docs/cli/headless/) in headless mode (e.g. from Jenkins or Argo). Used by the AAOS Builder AI review step and the Gemini AI Assistant utility.

## Scripts

| Script | Purpose |
|--------|--------|
| `gemini_environment.sh` | Sets and exports variables (prompt file, command line, artifact path, preview/location). Source this before other scripts. |
| `gemini_initialise.sh` | Cleans artifacts, installs/upgrades gemini-cli, writes `.gemini/settings.json`. If skills.yaml is found (`GEMINI_SKILLS_YAML` or `skills.yaml` next to prompt path), runs `gemini_skills_from_yaml.py` to populate `.gemini/skills/`. Skills file is always named `skills.yaml`. |
| `gemini_analysis.sh` | One prompt → single run. Two or three prompts → sequenced (context chaining; order matters). Set `GEMINI_PROMPT_FILE` (step 1), optionally `GEMINI_PROMPT_FILE_2` and `GEMINI_PROMPT_FILE_3` for sequenced. We do not ship single-prompt files. Default when unset: AAOS three-step. Requires `jq` for extraction. |

## Key environment variables

- **GEMINI_PROMPT_FILE** – Step 1 prompt file path or base64-encoded content.
- **GEMINI_PROMPT_FILE_2** – Optional step 2 prompt; required only for sequenced (two or three steps).
- **GEMINI_PROMPT_FILE_3** – Optional step 3 prompt (do not reorder).
- **GEMINI_COMMAND_LINE** – Full CLI invocation (e.g. `gemini --yolo --output-format json`). To pin the model and avoid auto-routing to preview-only models, add `--model <model name>` (e.g. `--model gemini-2.5-pro`).
- **GEMINI_PREVIEW_FEATURES**, **GEMINI_LOCATION_GLOBAL** – Passed into `.gemini/settings.json` and location.
- **GEMINI_SKILLS_YAML** – Optional path to `skills.yaml`. When set, `gemini_initialise.sh` converts it to `.gemini/skills/*/SKILL.md` (requires Python PyYAML). The skills file is always named `skills.yaml`.
- **GEMINI_ARTIFACT_PATH** – Directory for analysis output (default `gemini-assist`).

## Workspace skills

Skills are populated in `.gemini/skills/` before analysis from **skills.yaml** (always this filename; contains a `skills:` list of `name`, `description`, `system_instructions`). When the job finds `skills.yaml` next to the prompt path—or when `GEMINI_SKILLS_YAML` is set—it converts it to `.gemini/skills/<name>/SKILL.md` via `gemini_skills_from_yaml.py` (requires `pip install pyyaml`).

**Prompt vs skill:** The **prompt** is the *task* (the short invocation for this run). The **skill** is the *instruction* (how to do it: role, procedure, rules, output format). In skills, use "Procedure" or "Steps" for the steps to follow—reserve "task" for the prompt. Keep the prompt minimal; put all behavior in the skill.

## Prompt structure and customisation

**Layout (per workload):** Put prompts under e.g. `workloads/.../prompt/sequenced/`:

| File | Role |
|------|------|
| `step1_triage.txt` | Short task for step 1 (e.g. “Run triage… Follow your skill instructions.”). |
| `step2_rca.txt` | Step 2 task; may mention `step1_output.md` as prior context. |
| `step3_fixes.txt` | Step 3 task; may mention `step1_output.md` and `step2_output.md`. |
| `skills.yaml` | Single source of truth: `skills:` list with `name`, `description`, optional `output_schema`, `system_instructions` per skill. |

**Sequenced run:** For steps 2–3, `gemini_analysis.sh` builds a composed prompt: original step file + `## Context from previous step(s)` + contents of the prior `stepN_output.md`. Step outputs are written by extracting the CLI JSON (e.g. `.response`) into `step1_output.md` / `step2_output.md` / `step3_output.md`. Fix artifacts go under `GEMINI_ARTIFACT_PATH` (default `gemini-assist/`).

**How to customise:**

| What | How |
|------|-----|
| Different prompts | Set `GEMINI_PROMPT_FILE`, `GEMINI_PROMPT_FILE_2`, `GEMINI_PROMPT_FILE_3` (file path or base64). Do not reorder steps. |
| Different skills | Place `skills.yaml` beside those prompts, or set `GEMINI_SKILLS_YAML` (path or base64). |
| Model / CLI flags | Set `GEMINI_COMMAND_LINE` (e.g. add `--model <name>`). |
| Artifact dir / globs | `GEMINI_ARTIFACT_PATH`, `GEMINI_ARTIFACT_FILES_WILDCARD` (see `gemini_environment.sh`). |
| Defaults when unset | If all three prompt env vars are empty, defaults point at AAOS builder `prompt/sequenced/` (see `gemini_analysis.sh`). |

## Usage

- **Single or sequenced:** One prompt file → single run. For sequenced (context chaining), set `GEMINI_PROMPT_FILE` and `GEMINI_PROMPT_FILE_2` (and optionally `GEMINI_PROMPT_FILE_3`). Order matters. We do not ship single-prompt files. When no prompt env is set, default AAOS three-step prompts are used.

## Known issues

### Model pinning and `GEMINI_PREVIEW_FEATURES=FALSE`

- **What you configure:** You pin a model (via the `GEMINI_MODEL` environment variable or `--model <model name>` in the CLI) and set `GEMINI_PREVIEW_FEATURES=FALSE`, expecting only the pinned model to be used.
- **What happens:** The main analysis uses your pinned model. Follow-up or sub-agent calls may still *attempt* to use a preview model. The Gemini CLI's model-routing allows this (Pro for planning, Flash for implementation), and built-in sub-agents are enabled by default. Because preview is disabled, those calls fall back to your pinned model instead.
- **Bottom line:** The console logs may show that there were attempts made to access the preview models. In practice, only the pinned model is used; the "attempt to use preview model and then fallback" is internal behaviour and does not change the models actually used.
- **Recommended settings:** Enable preview and pin a model. Preview models are available only through the global endpoint, so set `GEMINI_LOCATION_GLOBAL=TRUE` with `GEMINI_PREVIEW_FEATURES=TRUE`, and pin via `GEMINI_MODEL` or `--model <name>` (e.g. `GEMINI_MODEL=gemini-2.5-pro`).
- **Related bug:** [google-gemini/gemini-cli#13475](https://github.com/google-gemini/gemini-cli/issues/13475) (closed; fix was reverted in [PR #13483](https://github.com/google-gemini/gemini-cli/pull/13483)).
- **Further reading:** [Sub Agents](https://geminicli.com/docs/core/subagents/), [model routing](https://github.com/google-gemini/gemini-cli/blob/3d4956aa57539977f64c9fc83de9334b0e6c8106/docs/reference/configuration.md).

### Model output quality and proposed fixes

- **Hallucination:** The model can occasionally invent paths, APIs, or references that do not match your tree or branch. This is  uncommon but possible.
- **Proposed fixes:** Suggestions in `gemini-assist/` (and in step outputs) are **assistive only**. They may be incomplete, wrong for your configuration, or miss edge cases. Always **verify** against the real build log, source, and your product constraints before applying changes.
- **Expectation:** Treat outputs as a starting point for triage and investigation—not a substitute for engineer review and further debugging when needed.

### `missing pgrep output` in the debug console

- **What it is:** A message that can appear in the Gemini CLI **debug console** (for example after tool use), not a generic operating-system error from your host.
- **Why it appears:** The CLI uses **process monitoring** around shell/tool runs: it may run `pgrep` to correlate child processes. If the child **exits very quickly**, `pgrep` can find no matching process. The tooling treats that as “missing pgrep output” and surfaces it in the debug console. In many cases this is **noise** from timing/race behaviour rather than evidence of a failed command.
- **Bottom line:** You can usually **ignore** this when the underlying tool run actually succeeded; it reflects internal bookkeeping, not necessarily a real failure on your machine or in your pipeline.
- **Related:** [google-gemini/gemini-cli#4095](https://github.com/google-gemini/gemini-cli/issues/4095).

### Linux: CLI hangs after OAuth (GNOME Keyring / keytar)

- **What happens:** On some Linux desktops (e.g. Ubuntu with GNOME), the CLI can **block silently** after authentication when token storage uses the system keyring and `keytar.setPassword()` does not return.
- **Workaround:** Set `GEMINI_FORCE_FILE_STORAGE=true` to use encrypted file storage instead of the keychain path (as described in upstream discussion).
- **Related bug:** [google-gemini/gemini-cli#21622](https://github.com/google-gemini/gemini-cli/issues/21622).

## Maintenance

| File | Role | When to touch |
|------|------|----------------|
| `gemini_environment.sh` | Defaults and exports for all jobs. | Adding a new `GEMINI_*` or `GOOGLE_*` env var; document in the header block. |
| `gemini_initialise.sh` | Cleanup, CLI install, auth, skills setup. | Changing skills resolution (e.g. new source for skills.yaml); flow order. |
| `gemini_analysis.sh` | Prompt resolution, single/sequenced run, JSON extraction. | Adding step 4+; changing default prompt dir; jq extraction paths. |
| `gemini_skills_from_yaml.py` | Converts `skills.yaml` → `.gemini/skills/<name>/SKILL.md`. | New skill YAML fields (e.g. `tools`, `tags`); SKILL.md frontmatter format. |

- **Skills schema:** `skills.yaml` has a top-level `skills:` list; each entry: `name` (required), `description`, `system_instructions`. The Python script writes frontmatter and body only; if Gemini CLI adds new frontmatter keys, extend `gemini_skills_from_yaml.py` and this table.
- **Prompts:** Generic filenames are `step1_triage.txt`, `step2_rca.txt`, `step3_fixes.txt`. Each job points to its own prompt directory; skills file is always `skills.yaml` beside those prompts (or via `GEMINI_SKILLS_YAML`).
- **PyYAML:** Required for skills conversion. Provided by `python3-yaml` (apt) in the utilities infra image; Builder/CTS images use pip or apt as per their Dockerfiles.
