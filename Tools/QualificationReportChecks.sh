#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-qualification-check.XXXXXX")"
cleanup() {
    rm -f "$temp_dir/telemetry.jsonl" "$temp_dir/pass.txt" "$temp_dir/gpu-required.txt"
    rmdir "$temp_dir" 2>/dev/null || true
}
trap cleanup EXIT

fixture="$temp_dir/telemetry.jsonl"
for frame in 1 2 3 4; do
    timestamp="0.$(printf '%03d' "$frame")"
    if [[ "$frame" == 1 ]]; then
        gpu="null"
    else
        gpu="0.5"
    fi
    printf '%s\n' "{\"schema_version\":1,\"run_id\":\"qualification-check\",\"scenario\":\"report-check\",\"device_model\":\"test-device\",\"os_version\":\"test-os\",\"frame\":$frame,\"preset\":\"fixture\",\"timestamp\":$timestamp,\"frame_interval_ms\":16.7,\"cpu_encode_ms\":1.0,\"gpu_ms\":$gpu,\"target_fps\":60,\"thermal_state\":\"nominal\",\"memory_mb\":100.0,\"drawable_width\":100,\"drawable_height\":100,\"command_status\":\"completed\"}" >> "$fixture"
done

QUAL_MIN_SAMPLES=4 QUAL_REQUIRE_GPU=0 QUAL_CPU_P95_MS=10 \
    "$repo_root/Tools/QualificationReport.sh" "$fixture" "$temp_dir/pass.txt" >/dev/null
grep -q '^result=PASS$' "$temp_dir/pass.txt"

if QUAL_MIN_SAMPLES=4 QUAL_REQUIRE_GPU=1 QUAL_CPU_P95_MS=10 \
    "$repo_root/Tools/QualificationReport.sh" "$fixture" "$temp_dir/gpu-required.txt" >/dev/null 2>&1; then
    echo "QualificationReport: GPU-required null-sample check unexpectedly passed" >&2
    exit 1
fi
grep -q '^result=FAIL$' "$temp_dir/gpu-required.txt"
grep -q 'no GPU timestamp' "$temp_dir/gpu-required.txt"

echo "Qualification report checks passed"
