#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BIN_PATH="/tmp/projectmd-pcm-level-checks-$$"
trap 'rm -f "$BIN_PATH"' EXIT

cc -std=c11 -Wall -Wextra -Werror \
    -I "$ROOT_DIR/Sources" \
    "$ROOT_DIR/Tools/PCMLevelChecks.c" \
    "$ROOT_DIR/Sources/ProjectMDPCMLevel.c" \
    -lm -o "$BIN_PATH"
"$BIN_PATH"
