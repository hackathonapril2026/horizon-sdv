# Gemini CLI integration

Scripts and environment for running the [Gemini CLI](https://geminicli.com/docs/cli/headless/) in headless mode (e.g. from Jenkins or Argo). Used by the AAOS Builder AI review step and the Gemini AI Assistant utility.

## Scripts

| Script | Purpose |
|--------|--------|
| `gemini_environment.sh` | Sets and exports variables (prompt file, command line, artifact path, preview/location). Source this before other scripts. |
| `gemini_initialise.sh` | Cleans artifacts, installs/upgrades gemini-cli, writes `.gemini/settings.json` (e.g. Vertex AI, preview features). |
| `gemini_analysis.sh` | **Single script:** runs one prompt (single) or 2–3 prompts (**sequenced** with context chaining; order matters). One file → single run; two or three → sequenced. Step outputs: `step1_output.md`, `step2_output.md`, `step3_output.md`. Set `GEMINI_PROMPT_FILE` (required), optionally `GEMINI_PROMPT_FILE_2` and `GEMINI_PROMPT_FILE_3`. When all unset, default AAOS three-step paths are used (Argo). Requires `jq` for extraction. Default single-prompt files use `*_single.txt` (e.g. `build_prompt_single.txt`, `cts_prompt_single.txt`). |

## Key environment variables

- **GEMINI_PROMPT_FILE** – Prompt file path or base64-encoded content (single run or step 1).
- **GEMINI_PROMPT_FILE_2**, **GEMINI_PROMPT_FILE_3** – Optional step 2/3 prompts (sequenced script; do not reorder).
- **GEMINI_COMMAND_LINE** – Full CLI invocation (e.g. `gemini --yolo --output-format json`). To pin the model and avoid auto-routing to preview-only models, add `--model <model name>` (e.g. `--model gemini-2.5-pro`).
- **GEMINI_PREVIEW_FEATURES**, **GEMINI_LOCATION_GLOBAL** – Passed into `.gemini/settings.json` and location.
- **GEMINI_ARTIFACT_PATH** – Directory for analysis output (default `gemini-assist`).

## Usage

- **Single or sequenced:** Use `gemini_analysis.sh`. Set only `GEMINI_PROMPT_FILE` for a single run; set `GEMINI_PROMPT_FILE_2` and/or `GEMINI_PROMPT_FILE_3` for **sequenced** runs (order matters; do not reorder). When no prompt env is set, default AAOS three-step prompts are used (Argo ai-review). Default single-prompt files per workload use the `*_single.txt` naming (e.g. `build_prompt_single.txt`, `cts_prompt_single.txt`).

## Known Issues <a name="known-issues"></a>

### Model pinning and `GEMINI_PREVIEW_FEATURES=FALSE`

**What you configure:** You pin a model (via the `GEMINI_MODEL` environment variable or `--model <model name>` in the CLI) and set `GEMINI_PREVIEW_FEATURES=FALSE`, expecting only the pinned model to be used.

**What happens:** The main analysis uses your pinned model. Follow-up or sub-agent calls may still *attempt* to use a preview model. The Gemini CLI’s model-routing allows this (Pro for planning, Flash for implementation), and built-in sub-agents are enabled by default. Because preview is disabled, those calls fall back to your pinned model instead.

**Bottom line:** The console logs may show that there were attempts made to access the preview models. In practice, only the pinned
model is used, the “attempt to use preview model and then fallback” is internal behavior and does not change the models actually used.

**Recommended Settings:** It is recommended to enable the preview feature and also pin a model (via the `GEMINI_MODEL` environment variable or `--model <model name>` in the CLI). Currently preview models are available only through global endpoint. Hence to access preview models `GEMINI_LOCATION_GLOBAL` must be set to `TRUE` along with `GEMINI_PREVIEW_FEATURES=TRUE`.
- `GEMINI_PREVIEW_FEATURES=true`
- `GEMINI_LOCATION_GLOBAL=true`
- `GEMINI_MODEL=gemini-2.5-pro` (replace gemini-2.5-pro with the model of your choice)

**Related bug:** https://github.com/google-gemini/gemini-cli/issues/13475
* **Note** the bug status is closed, but the fix was reverted in this issue: https://github.com/google-gemini/gemini-cli/pull/13483

**Further Reading:** [Sub Agents](https://geminicli.com/docs/core/subagents/), [model routing](https://github.com/google-gemini/gemini-cli/blob/3d4956aa57539977f64c9fc83de9334b0e6c8106/docs/reference/configuration.md).
