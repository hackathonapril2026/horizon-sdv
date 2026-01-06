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
    echo -r "${GREEN}Starting analysis using ${prompt_file}${NC}"
    if [ -n "${GEMINI_ANALYSIS_PATH}" ]; then
        cd "${GEMINI_ANALYSIS_PATH}" || exit
    fi
    if ! eval "cat ${prompt_file} | ${GEMINI_COMMAND_LINE} > ${GEMINI_OUTPUT_FILE_NAME}"; then
        RESULT="$?"
        echo -r "${RED}ERROR: analysis failed.${NC}"
    else
        echo -r "${GREEN}Completed analysis using ${prompt_file}${NC}"
    fi
    if [ -n "${GEMINI_ANALYSIS_PATH}" ]; then
        cd - || exit
    fi
}

# Main
gemini_analysis
# Return result
exit "$RESULT"
