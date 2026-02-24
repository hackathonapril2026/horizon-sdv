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
# Initialise / update gemini-cli.
#
# Note: only GEMINI_API_KEY or Vertex AI non-interactive mode.
#

# Include common functions and variables.
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")"/gemini_environment.sh "$0"

RESULT=0

# Upgrade/install gemini-cli
function gemini_install() {
    if [ -n "$GEMINI_CLI_VERSION" ]; then
        echo -e "${GREEN}Installing gemini-cli@${GEMINI_CLI_VERSION}${NC}"
        if sudo npm install -g @google/gemini-cli@"${GEMINI_CLI_VERSION}"; then
            echo -e "${GREEN}Installed gemini-cli@${GEMINI_CLI_VERSION}${NC}"
        else
            RESULT=$?
            echo -e "${RED}Installing gemini-cli@${GEMINI_CLI_VERSION} failed ($RESULT)${NC}"
        fi
    fi
}

# Cleanup ahead of analysis (precautionary).
function gemini_cleanup() {
    echo -e "${GREEN}Cleaning up old artifacts...${NC}"
    rm -rf "${GEMINI_ARTIFACT_PATH}"
    rm -rf .gemini
    rm -f step*.*
    rm -f gemini-client-error.zip
    local files=()
    for f in $GEMINI_ARTIFACT_FILES_WILDCARD; do
        [[ -e "$f" ]] && files+=("$f")
    done
    # shellcheck disable=SC2086
    rm -f ${GEMINI_OUTPUT_FILE_WILDCARD}
    rm -f "${GEMINI_PROMPT_FILENAME}"
    echo -e "${GREEN}Cleaned up old artifacts.${NC}"
}

# Setup authentication
function gemini_authentication() {
    if [[ "${GOOGLE_GENAI_USE_VERTEXAI}" == "True" ]]; then
        echo -e "${GREEN}Setup Vertex AI in non-interactive mode${NC}"
        export GOOGLE_GENAI_USE_VERTEXAI="${GOOGLE_GENAI_USE_VERTEXAI}"
        # Gemini 1st looks to current directory before ${HOME} etc. This benefits Jenkins when running
        # from within a workspace.
        mkdir -p .gemini && [ "$GEMINI_PREVIEW_FEATURES" = "True" ] && echo '{ "security": { "auth": { "selectedType": "vertex-ai" } }, "general": { "previewFeatures": true } }' > .gemini/settings.json || echo '{ "security": { "auth": { "selectedType": "vertex-ai" } } }' > .gemini/settings.json
    fi
}

# Main
gemini_cleanup
gemini_install
gemini_authentication
exit "$RESULT"
