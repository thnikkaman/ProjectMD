#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
VENDOR_DIR="$ROOT_DIR/vendor/projectm/libprojectM-4.1.7/vendor/projectm-eval/projectm-eval"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-projectm-bridge.XXXXXX")"
cleanup() {
    for file in "$BUILD_DIR"/*; do
        [[ -e "$file" ]] || continue
        rm -f "$file"
    done
    rmdir "$BUILD_DIR" 2>/dev/null || true
}
trap cleanup EXIT

COMMON_FLAGS=(
    -std=c11 -Wall -Wextra -Werror -D_POSIX_C_SOURCE=200809L
    -Wno-unused-parameter -Wno-implicit-function-declaration
    # projectm-eval is vendored generated C.  Keep its unused parser state
    # from turning a valid bridge check into a host compiler-version failure
    # while retaining -Werror for the bridge and harness sources.
    -Wno-unused-but-set-variable
    -I "$ROOT_DIR/Sources"
    -I "$VENDOR_DIR/.."
    -I "$VENDOR_DIR"
)
if printf '' | cc -Werror -Wno-calloc-transposed-args -x c - -fsyntax-only >/dev/null 2>&1; then
    COMMON_FLAGS+=(-Wno-calloc-transposed-args)
fi
VENDOR_SOURCES=(
    "$VENDOR_DIR/Compiler.c"
    "$VENDOR_DIR/Scanner.c"
    "$VENDOR_DIR/CompileContext.c"
    "$VENDOR_DIR/CompilerFunctions.c"
    "$VENDOR_DIR/ExpressionTree.c"
    "$VENDOR_DIR/MemoryBuffer.c"
    "$VENDOR_DIR/TreeFunctions.c"
    "$VENDOR_DIR/TreeVariables.c"
    "$VENDOR_DIR/api/projectm-eval.c"
)

cc "${COMMON_FLAGS[@]}" "${VENDOR_SOURCES[@]}" \
    "$ROOT_DIR/Sources/ProjectMDProjectMBridge.c" \
    "$ROOT_DIR/Tools/ProjectMBridgeChecks.c" -lm \
    -o "$BUILD_DIR/projectmd-projectm-bridge-checks"
"$BUILD_DIR/projectmd-projectm-bridge-checks"
