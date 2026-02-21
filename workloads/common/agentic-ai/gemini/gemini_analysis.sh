#!/usr/bin/env bash

# Copyright (c) 2026 Accenture, All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#         http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Description:
# Single Gemini analysis script: runs one prompt (single) or 2–3 prompts (sequenced with
# context chaining) depending on how many prompt files are set. One prompt file → single
# run; two or three → sequenced (order matters; do not reorder). When all are unset,
# default AAOS three-step paths are used (Argo ai-review). Requires jq for extraction.
#
set -o pipefail

SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
source "${SCRIPT_DIR}"/gemini_environment.sh "$0"

REPO_ROOT="${REPO_ROOT:-/workspace}"
DEFAULT_PROMPT_DIR="${REPO_ROOT}/workloads/android/pipelines/builds/aaos_builder/prompt/sequenced"
DEFAULT_P1="${DEFAULT_PROMPT_DIR}/build_prompt_deep_step1_triage.txt"
DEFAULT_P2="${DEFAULT_PROMPT_DIR}/build_prompt_deep_step2_rca.txt"
DEFAULT_P3="${DEFAULT_PROMPT_DIR}/build_prompt_deep_step3_fixes.txt"

RESULT=0

normalize_prompt_var() {
    local var_name="$1"
    local val="${!var_name:-}"
    [ -z "$val" ] && return 0
    if [ -f "$val" ] && [ -r "$val" ]; then
        printf -v "$var_name" '%s' "$(base64 < "$val" | tr -d '\n')"
    fi
}

resolve_prompt_to_file() {
    local spec="$1"
    local out_name="$2"
    if [ -z "${spec}" ]; then echo ""; return 0; fi
    if [ -f "${spec}" ]; then echo "${spec}"; return 0; fi
    local decoded="${out_name:-step_prompt.txt}"
    if echo "${spec}" | base64 -d > "${decoded}" 2>/dev/null && [ -s "${decoded}" ]; then
        echo "${decoded}"; return 0
    fi
    rm -f "${decoded}"; echo ""; return 0
}

extract_last_output_to() {
    local out_file="$1"
    local latest=""
    for f in headless_output*.json; do
        [ -f "$f" ] || continue
        if [ -z "$latest" ] || [ "$f" -nt "$latest" ]; then latest="$f"; fi
    done
    if [ -z "${latest}" ] || [ ! -f "${latest}" ]; then
        echo -e "${RED}No headless_output*.json found to extract.${NC}"
        echo "(Step output missing)" > "${out_file}"; return 1
    fi
    if command -v jq >/dev/null 2>&1; then
        jq -r '.candidates[0].content.parts[0].text // .outputText // .text // .result // empty' "${latest}" 2>/dev/null | head -c 500000 > "${out_file}"
        [ ! -s "${out_file}" ] && jq -rs '[.[] | .candidates[0].content.parts[0].text? // .outputText? // .text? // empty] | add // empty' "${latest}" 2>/dev/null | head -c 500000 > "${out_file}"
    fi
    if [ ! -s "${out_file}" ]; then
        echo -e "${ORANGE}Could not extract text with jq; writing raw tail of ${latest}${NC}"
        tail -c 100000 "${latest}" > "${out_file}" || true
    fi
    echo -e "${GREEN}Wrote step output to ${out_file}${NC}"
    return 0
}

# Run one prompt: cat prompt file to CLI, tee to JSON, move artifacts. Uses global GEMINI_*.
run_one_prompt() {
    local prompt_file="$1"
    local out_json="${2:-${GEMINI_OUTPUT_FILE_NAME}}"
    if [ -z "${prompt_file}" ] || [ ! -f "${prompt_file}" ]; then return 1; fi
    echo -e "${GREEN}Starting analysis using ${prompt_file}${NC}"
    cat "${prompt_file}" | eval "${GEMINI_COMMAND_LINE}" | tee "${out_json}"
    RESULT=${PIPESTATUS[1]}
    if [ "${RESULT}" -eq 0 ]; then
        echo -e "${GREEN}Completed analysis using ${prompt_file}${NC}"
        if [ ! -d "${GEMINI_ARTIFACT_PATH}" ]; then
            if compgen -G "${GEMINI_ARTIFACT_FILES_WILDCARD}" > /dev/null; then
                mkdir -p "${GEMINI_ARTIFACT_PATH}"
                # shellcheck disable=SC2086
                mv ${GEMINI_ARTIFACT_FILES_WILDCARD} "${GEMINI_ARTIFACT_PATH}" 2>/dev/null || true
                echo -e "${ORANGE}Directory ${GEMINI_ARTIFACT_PATH} created and file(s) moved.${NC}"
            fi
        fi
    fi
    if [ "${RESULT}" -ne 0 ] && compgen -G "/tmp/gemini-client-error-*.json" > /dev/null; then
        zip -j /tmp/gemini-client-error.zip /tmp/gemini-client-error-*.json 2>/dev/null || true
        cp /tmp/gemini-client-error.zip "${WORKSPACE}"/gemini-client-error.zip 2>/dev/null || true
        # So Argo storage step can archive it (shared aaos-cache volume)
        if [ -n "${GEMINI_DEEP_SCAN_PATH:-}" ] && [ -d "${GEMINI_DEEP_SCAN_PATH}" ]; then
            cp /tmp/gemini-client-error.zip "${GEMINI_DEEP_SCAN_PATH%/}"/gemini-client-error.zip 2>/dev/null || true
        fi
    fi
    return "${RESULT}"
}

USE_DEFAULT_PROMPTS=0
[ -z "${GEMINI_PROMPT_FILE:-}" ] && USE_DEFAULT_PROMPTS=1
normalize_prompt_var GEMINI_PROMPT_FILE
normalize_prompt_var GEMINI_PROMPT_FILE_2
normalize_prompt_var GEMINI_PROMPT_FILE_3

p1_file="$(resolve_prompt_to_file "${GEMINI_PROMPT_FILE}" "step1_prompt.txt")"
[ -z "$p1_file" ] && p1_file="${DEFAULT_P1}"
if [ -z "${p1_file}" ] || [ ! -f "${p1_file}" ]; then
    echo -e "${RED}Prompt required: set GEMINI_PROMPT_FILE or use default.${NC}"
    exit 1
fi

p2_file="$(resolve_prompt_to_file "${GEMINI_PROMPT_FILE_2}" "step2_prompt.txt")"
[ -z "$p2_file" ] && [ "${USE_DEFAULT_PROMPTS}" -eq 1 ] && p2_file="${DEFAULT_P2}"
p3_file="$(resolve_prompt_to_file "${GEMINI_PROMPT_FILE_3}" "step3_prompt.txt")"
[ -z "$p3_file" ] && [ "${USE_DEFAULT_PROMPTS}" -eq 1 ] && p3_file="${DEFAULT_P3}"

if [ -n "${p2_file}" ] && [ -f "${p2_file}" ] || [ -n "${p3_file}" ] && [ -f "${p3_file}" ]; then
    # Sequenced: 2 or 3 steps with context chaining (order matters; do not reorder)
    run_one_prompt "${p1_file}" "${GEMINI_OUTPUT_FILE_NAME}" || { RESULT=$?; exit "${RESULT}"; }
    extract_last_output_to "step1_output.md" || true

    if [ -n "${p2_file}" ] && [ -f "${p2_file}" ]; then
        composed="step2_composed.txt"
        { cat "${p2_file}"; echo ""; echo "---"; echo "## Context from previous step"; echo ""; cat step1_output.md 2>/dev/null || true; } > "${composed}"
        run_one_prompt "${composed}" "${GEMINI_OUTPUT_FILE_NAME}" || { RESULT=$?; exit "${RESULT}"; }
        extract_last_output_to "step2_output.md" || true
    fi

    if [ -n "${p3_file}" ] && [ -f "${p3_file}" ]; then
        composed="step3_composed.txt"
        if [ -f step2_output.md ]; then ctx=step2_output.md; else ctx=step1_output.md; fi
        { cat "${p3_file}"; echo ""; echo "---"; echo "## Context from previous step(s)"; echo ""; cat "${ctx}" 2>/dev/null || true; } > "${composed}"
        run_one_prompt "${composed}" "${GEMINI_OUTPUT_FILE_NAME}" || { RESULT=$?; exit "${RESULT}"; }
        extract_last_output_to "step3_output.md" || true
    fi

    # Copy step markdown into gemini-assist so storage/artifact list can archive them
    dest_dir="${GEMINI_ARTIFACT_PATH:-gemini-assist}"
    if [[ "$dest_dir" != /* ]]; then dest_dir="${PWD}/${dest_dir}"; fi
    mkdir -p "${dest_dir}"
    for f in step1_output.md step2_output.md step3_output.md; do
        [ -f "${f}" ] && cp -f "${f}" "${dest_dir}/" && echo -e "${GREEN}Copied ${f} to ${dest_dir}${NC}"
    done

    [ -n "${GEMINI_DEEP_SCAN_PATH:-}" ] && [ -d "${GEMINI_ARTIFACT_PATH:-/gemini-assist}" ] && echo -e "${GREEN}Sequenced analysis complete; artifacts in ${GEMINI_ARTIFACT_PATH:-/gemini-assist}${NC}"
else
    # Single prompt
    run_one_prompt "${p1_file}" || RESULT=$?
fi

exit "${RESULT}"
