# Gemini CLI integration

Scripts and environment for running the [Gemini CLI](https://geminicli.com/docs/cli/headless/) in headless mode (e.g. from Jenkins or Argo). Used by the AAOS Builder AI review step and the Gemini AI Assistant utility.

## Scripts

| Script | Purpose |
|--------|--------|
| `gemini_environment.sh` | Sets and exports variables (prompt file, command line, artifact path, preview/location). Source this before other scripts. |
| `gemini_initialise.sh` | Cleans artifacts, installs/upgrades gemini-cli, writes `.gemini/settings.json` (e.g. Vertex AI, preview features). |
| `gemini_analysis.sh` | **Single script:** runs one prompt (single) or 2–3 prompts (phased with context chaining) depending on how many prompt files are set. One file → single run; two or three → phased. Phase outputs: `phase1_output.md`, `phase2_output.md`, `phase3_output.md`. Set `GEMINI_PROMPT_FILE` (required), optionally `GEMINI_PROMPT_FILE_2` and `GEMINI_PROMPT_FILE_3`. When all unset, default AAOS three-phase paths are used (Argo). Requires `jq` for phased extraction. Default single-prompt files use `*_single.txt` (e.g. `build_prompt_single.txt`, `cts_prompt_single.txt`). |

## Key environment variables

- **GEMINI_PROMPT_FILE** – Prompt file path or base64-encoded content (single run or phase 1).
- **GEMINI_PROMPT_FILE_2**, **GEMINI_PROMPT_FILE_3** – Optional phase 2/3 prompts (phased script).
- **GEMINI_COMMAND_LINE** – Full CLI invocation (e.g. `gemini --yolo --debug --output-format json`). To pin the model and avoid auto-routing to preview-only models, add `--model <model name>` (e.g. `--model gemini-2.5-pro`).
- **GEMINI_PREVIEW_FEATURES**, **GEMINI_LOCATION_GLOBAL** – Passed into `.gemini/settings.json` and location.
- **GEMINI_ARTIFACT_PATH** – Directory for analysis output (default `gemini-assist`).
- **GEMINI_DEEP_SCAN_PATH** – When set, the AAOS Argo/Jenkins flow uses default three-phase prompts in `gemini_analysis.sh`.

## Usage

- **Single or multi-phase:** Use `gemini_analysis.sh`. Set only `GEMINI_PROMPT_FILE` for a single run; set `GEMINI_PROMPT_FILE_2` and/or `GEMINI_PROMPT_FILE_3` for phased runs. When no prompt env is set, default AAOS three-phase prompts are used (Argo ai-review). Default single-prompt files per workload use the `*_single.txt` naming (e.g. `build_prompt_single.txt`, `cts_prompt_single.txt`).
