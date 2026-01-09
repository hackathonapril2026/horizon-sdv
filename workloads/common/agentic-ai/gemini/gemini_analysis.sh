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
# Use gemini AI assistant in headless mode.
#
set -o pipefail

source "$(dirname "${BASH_SOURCE[0]}")"/gemini_environment.sh "$0"

RESULT=0

# Run gemini cli in headless mode on requested artifacts using provided
# prompt file.
function gemini_analysis() {

    local prompt_file="${GEMINI_PROMPT_FILE}"
    # Check whether we have a real file or simply a file parameter
    if [ ! -f "${GEMINI_PROMPT_FILE}" ]; then
        # Base64 encoded File parameter, so convert to actual file.
        if [ -n "${GEMINI_PROMPT_FILE}" ]; then
            prompt_file="prompt_file.txt"
            echo -e "${GREEN}Convert file parameter to ${prompt_file}${NC}"
            echo "${GEMINI_PROMPT_FILE}" | base64 -d > "${prompt_file}"
        fi
    else
        echo -e "${GREEN}Using Physical prompt: ${GEMINI_PROMPT_FILE}${NC}"
    fi

    # Start analysis
    echo -e "${GREEN}Starting analysis using ${prompt_file}${NC}"
    cat "${prompt_file}" | eval "${GEMINI_COMMAND_LINE}" | tee "${GEMINI_OUTPUT_FILE_NAME}"
    RESULT=${PIPESTATUS[1]}
    if [ "${RESULT}" -eq 0 ]; then
        echo -e "${GREEN}Completed analysis using ${prompt_file}${NC}"
        if [ ! -d "${WORKSPACE}"/"${GEMINI_ARTIFACT_PATH}" ]; then
            echo -e "${ORANGE}Directory ${GEMINI_ARTIFACT_PATH} missing, check if analysis just forgot ....${NC}"
            # Check if a file matching expected analysis file format.
            if compgen -G "${GEMINI_ARTIFACT_FILES_WILDCARD}" > /dev/null; then
                mkdir -p "${WORKSPACE}"/"${GEMINI_ARTIFACT_PATH}"
                # shellcheck disable=SC2086
                mv ${GEMINI_ARTIFACT_FILES_WILDCARD} "${WORKSPACE}"/"${GEMINI_ARTIFACT_PATH}"
                echo -e "${ORANGE}Directory ${GEMINI_ARTIFACT_PATH} created and file(s) moved:.${NC}"
                ls "${WORKSPACE}"/"${GEMINI_ARTIFACT_PATH}"
            else
                echo -e "${RED}ERROR: analysis did not create the ${GEMINI_ARTIFACT_PATH} content${NC}"
                echo -e "${RED}Review directory content for non-standard markdown reports:${NC}"
                ls -l
                RESULT=1
            fi
        fi
    fi
    if [ "${RESULT}" -ne 0 ]; then
        echo -e "${RED}ERROR: analysis failed.${NC}"
        ls -l /tmp/gemini-client-error-*.json
        cp -f /tmp/gemini-client-error-*.json "${WORKSPACE}"/gemini-client-error.json || true
        ls -l "${WORKSPACE}"
    fi
}

# Main
gemini_analysis
# Return result
exit "$RESULT"
