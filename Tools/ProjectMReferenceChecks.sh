#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
VENDOR_DIR="$ROOT_DIR/vendor/projectm/libprojectM-4.1.7/vendor/projectm-eval/projectm-eval"
FIXTURE="$ROOT_DIR/tests/conformance/fixtures/projectm-reference-edge.milk"
EXPECTED="$ROOT_DIR/tests/conformance/reference/projectm-reference-edge.expected"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-projectm-reference.XXXXXX")"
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
    # The parser is generated vendor code; do not let its unused parser state
    # become a host compiler-version failure.
    -Wno-unused-but-set-variable
    -I "$ROOT_DIR/vendor/projectm/libprojectM-4.1.7/vendor/projectm-eval"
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
    "$ROOT_DIR/Tools/ProjectMReferenceRunner.c" -lm \
    -o "$BUILD_DIR/projectmd-projectm-reference"
"$BUILD_DIR/projectmd-projectm-reference" "$FIXTURE" > "$BUILD_DIR/actual"
cmp -s "$BUILD_DIR/actual" "$EXPECTED" || {
    echo "ProjectM reference output changed" >&2
    diff -u "$EXPECTED" "$BUILD_DIR/actual" >&2 || true
    exit 1
}
echo "ProjectM reference checks passed"
