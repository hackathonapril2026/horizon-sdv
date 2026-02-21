# Gemini AI Assistant utility

Jenkins job that runs the Gemini AI assistant CLI against user-provided artifacts. You supply a command to fetch artifacts (e.g. from GCS) and a prompt file; the job runs the CLI in headless mode and archives the output.

## Parameters

- **GEMINI_ARTIFACTS_COMMAND** (required) – Command to populate the workspace with content to analyse (e.g. `gcloud storage cp -r gs://bucket/path/ .`).
- **GEMINI_PROMPT_FILE** (required) – Step 1 prompt file (upload only). Guides the AI’s analysis.
- **GEMINI_PROMPT_FILE_2** (optional) – Step 2 prompt file (upload). For sequenced runs; when set with step 1, analysis runs in two or three steps with context chaining (order matters).
- **GEMINI_PROMPT_FILE_3** (optional) – Step 3 prompt file (upload). For sequenced runs; when set with step 1 (and optionally step 2), analysis runs in three steps.
- **GEMINI_COMMAND_LINE** – Full Gemini CLI invocation (e.g. `gemini --yolo --debug --output-format json`). To pin the model and avoid auto-routing to preview-only models, add `--model <model name>` (e.g. `--model gemini-2.5-pro`).
- **GEMINI_API_KEY** – Optional API key for Gemini.

Prompts are provided only via upload; there are no workspace path parameters.

## Artifacts

- `gemini-assist/*` – Analysis output (e.g. proposed fixes).
- `headless_output*.json` – Raw CLI output.
- `step1_output.md`, `step2_output.md`, `step3_output.md` – Extracted step outputs when using sequenced prompts.
- `gemini-client-error.zip` – Error report if the CLI fails.

## See also

- Scripts: `workloads/common/agentic-ai/gemini/` (e.g. `gemini_analysis.sh`).
- AAOS Builder AI review: `workloads/android/pipelines/builds/aaos_builder/` (sequenced prompts for deep scan).
