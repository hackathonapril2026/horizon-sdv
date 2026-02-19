# Gemini AI Assistant utility

Jenkins job that runs the Gemini AI assistant CLI against user-provided artifacts. You supply a command to fetch artifacts (e.g. from GCS) and a prompt file; the job runs the CLI in headless mode and archives the output.

## Parameters

- **GEMINI_ARTIFACTS_COMMAND** (required) – Command to populate the workspace with content to analyse (e.g. `gcloud storage cp -r gs://bucket/path/ .`).
- **GEMINI_PROMPT_FILE** (required) – Phase 1 prompt file (upload only). Guides the AI’s analysis.
- **GEMINI_PROMPT_FILE_2** (optional) – Phase 2 prompt file (upload). For phased testing; when set with phase 1, analysis runs in two or three phases with context chaining.
- **GEMINI_PROMPT_FILE_3** (optional) – Phase 3 prompt file (upload). For phased testing; when set with phase 1 (and optionally phase 2), analysis runs in three phases.
- **GEMINI_COMMAND_LINE** – Full Gemini CLI invocation (e.g. `gemini --yolo --debug --output-format json`). To pin the model and avoid auto-routing to preview-only models, add `--model <model name>` (e.g. `--model gemini-2.5-pro`).
- **GEMINI_API_KEY** – Optional API key for Gemini.

Prompts are provided only via upload; there are no workspace path parameters.

## Artifacts

- `gemini-assist/*` – Analysis output (e.g. proposed fixes).
- `headless_output*.json` – Raw CLI output.
- `phase1_output.md`, `phase2_output.md`, `phase3_output.md` – Extracted phase outputs when using phased prompts.
- `gemini-client-error.zip` – Error report if the CLI fails.

## See also

- Scripts: `workloads/common/agentic-ai/gemini/` (e.g. `gemini_analysis.sh`).
- AAOS Builder AI review: `workloads/android/pipelines/builds/aaos_builder/` (phased prompts for deep scan).
