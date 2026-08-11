#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "usage: $0 telemetry.jsonl [report.txt]" >&2
    exit 2
fi

INPUT="$1"
if [[ "$INPUT" != "-" && ! -f "$INPUT" ]]; then
    echo "QualificationReport: input does not exist: $INPUT" >&2
    exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPORT_PATH="${2:-${INPUT%.jsonl}.report.txt}"
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-qualification.XXXXXX")"
cleanup() {
    for file in "$TEMP_DIR"/*; do
        [[ -e "$file" ]] || continue
        rm -f "$file"
    done
    rmdir "$TEMP_DIR" 2>/dev/null || true
}
trap cleanup EXIT

TARGET_FPS="${QUAL_TARGET_FPS:-60}"
MIN_SAMPLES="${QUAL_MIN_SAMPLES:-60}"
MIN_SECONDS="${QUAL_MIN_SECONDS:-0}"
WARMUP_SECONDS="${QUAL_WARMUP_SECONDS:-0}"
CPU_P95_BUDGET="${QUAL_CPU_P95_MS:-$(awk -v fps="$TARGET_FPS" 'BEGIN { print (1000 / fps) * 0.15 }')}"
GPU_P95_BUDGET="${QUAL_GPU_P95_MS:-$(awk -v fps="$TARGET_FPS" 'BEGIN { print (1000 / fps) * 0.70 }')}"
INTERVAL_P95_BUDGET="${QUAL_INTERVAL_P95_MS:-$(awk -v fps="$TARGET_FPS" 'BEGIN { print (1000 / fps) * 1.25 }')}"
MEMORY_SLOPE_BUDGET="${QUAL_MEMORY_SLOPE_MB_PER_MIN:-1}"
REQUIRE_GPU="${QUAL_REQUIRE_GPU:-0}"
ALLOW_SERIOUS="${QUAL_ALLOW_SERIOUS:-0}"
ALLOW_MULTIPLE_RUNS="${QUAL_ALLOW_MULTIPLE_RUNS:-0}"

SUMMARY_PATH="$TEMP_DIR/summary.json"
if ! jq -s \
    --argjson target_fps "$TARGET_FPS" \
    --argjson warmup_seconds "$WARMUP_SECONDS" \
    'def numeric($key): map(select(.[$key] != null and (.[$key] | type) == "number") | .[$key]);
     def percentile($values; $p):
       ($values | sort) as $sorted |
       ($sorted | length) as $count |
       if $count == 0 then null
       else
         (($count - 1) * $p) as $rank |
         ($rank | floor) as $low |
         ($rank | ceil) as $high |
         if $low == $high then $sorted[$low]
         else $sorted[$low] + (($sorted[$high] - $sorted[$low]) * ($rank - $low))
         end
       end;
     def stats($values):
       if ($values | length) == 0 then
         {count: 0, min: null, p50: null, p95: null, p99: null, p999: null, max: null}
       else
         {count: ($values | length), min: ($values | min), p50: percentile($values; 0.50),
          p95: percentile($values; 0.95), p99: percentile($values; 0.99),
          p999: percentile($values; 0.999), max: ($values | max)}
       end;
     def completed_status:
       .command_status == "completed" or
       .command_status == "MTLCommandBufferStatus(rawValue: 4)";
     . as $rows |
     (map(select(.schema_version == 1)) | length) as $schema_rows |
     (map(select(.schema_version == 1 and
                 completed_status)) ) as $valid |
     (if ($valid | length) > 1 then
        (($valid | map(.timestamp) | min) as $start |
         ($valid | map(.timestamp) | max) as $end |
         ($end - $start))
      else 0 end) as $duration |
     (if ($valid | length) > 0 and $warmup_seconds > 0 then
        ($valid | map(.timestamp) | min) as $start |
        $valid | map(select(.timestamp >= ($start + $warmup_seconds)))
      else $valid end) as $steady |
     ($steady | map(select(.frame_interval_ms != null and (.frame_interval_ms | type) == "number") | .frame_interval_ms)) as $intervals |
     ($steady | map(select(.cpu_encode_ms != null and (.cpu_encode_ms | type) == "number") | .cpu_encode_ms)) as $cpu |
     ($steady | map(select(.gpu_ms != null and (.gpu_ms | type) == "number") | .gpu_ms)) as $gpu |
     ($steady | map(select(.memory_mb != null and (.memory_mb | type) == "number") | .memory_mb)) as $memory |
     ($steady | map(select(.memory_mb != null and (.memory_mb | type) == "number"))) as $steady_memory |
     (if ($steady_memory | length) > 1 and ($steady | length) > 1
         and ($steady[-1].timestamp > $steady[0].timestamp) then
        (($steady_memory[0].memory_mb - $steady_memory[-1].memory_mb) * -1 /
         (($steady[-1].timestamp - $steady[0].timestamp) / 60.0))
      else null end) as $memory_slope |
     (map(.run_id // "legacy") | unique) as $run_ids |
     {schema_rows: $schema_rows, total_rows: ($rows | length), valid_rows: ($steady | length),
      valid_rows_before_warmup: ($valid | length), warmup_seconds: $warmup_seconds,
      target_fps: $target_fps, duration_seconds: (if ($steady | length) > 1 then
        (($steady | map(.timestamp) | max) - ($steady | map(.timestamp) | min)) else 0 end),
      interval_ms: stats($intervals), cpu_encode_ms: stats($cpu), gpu_ms: stats($gpu),
      memory_mb: stats($memory), memory_slope_mb_per_min: $memory_slope,
      run_ids: $run_ids, run_count: ($run_ids | length),
      run_id: (if ($run_ids | length) == 1 then $run_ids[0] else "multiple" end),
      scenario: (if ($valid | length) > 0 then ($valid[0].scenario // "legacy") else "unknown" end),
      device_model: (if ($valid | length) > 0 then ($valid[0].device_model // "legacy") else "unknown" end),
      os_version: (if ($valid | length) > 0 then ($valid[0].os_version // "legacy") else "unknown" end),
      serious_rows: ($valid | map(select(.thermal_state == "serious")) | length),
      critical_rows: ($valid | map(select(.thermal_state == "critical")) | length),
      unknown_gpu_rows: ($valid | map(select(.gpu_ms == null)) | length),
      command_errors: ($rows | map(select(completed_status | not)) | length),
      first_timestamp: (if ($valid | length) > 0 then $valid[0].timestamp else null end),
      last_timestamp: (if ($valid | length) > 0 then $valid[-1].timestamp else null end)}' \
    "$INPUT" > "$SUMMARY_PATH"; then
    echo "QualificationReport: invalid JSONL: $INPUT" >&2
    exit 1
fi

read_summary() {
    jq -r "$1" "$SUMMARY_PATH"
}

TOTAL_ROWS="$(read_summary '.total_rows')"
VALID_ROWS="$(read_summary '.valid_rows')"
DURATION_SECONDS="$(read_summary '.duration_seconds')"
CPU_P95="$(read_summary '.cpu_encode_ms.p95 // 0')"
GPU_P95="$(read_summary '.gpu_ms.p95 // 0')"
INTERVAL_P95="$(read_summary '.interval_ms.p95 // 0')"
MEMORY_SLOPE="$(read_summary '.memory_slope_mb_per_min // 0')"
SERIOUS_ROWS="$(read_summary '.serious_rows')"
CRITICAL_ROWS="$(read_summary '.critical_rows')"
UNKNOWN_GPU_ROWS="$(read_summary '.unknown_gpu_rows')"
COMMAND_ERRORS="$(read_summary '.command_errors')"
RUN_COUNT="$(read_summary '.run_count')"
RUN_ID="$(read_summary '.run_id')"
SCENARIO="$(read_summary '.scenario')"
DEVICE_MODEL="$(read_summary '.device_model')"
OS_VERSION="$(read_summary '.os_version')"

PASS=1
REASONS=()
if (( VALID_ROWS < MIN_SAMPLES )); then
    PASS=0
    REASONS+=("valid sample count ${VALID_ROWS} < ${MIN_SAMPLES}")
fi
if (( $(awk -v actual="$DURATION_SECONDS" -v expected="$MIN_SECONDS" 'BEGIN { print (actual < expected) ? 1 : 0 }') )); then
    PASS=0
    REASONS+=("duration ${DURATION_SECONDS}s < ${MIN_SECONDS}s")
fi
if (( COMMAND_ERRORS > 0 )); then
    PASS=0
    REASONS+=("${COMMAND_ERRORS} command buffers did not complete")
fi
if (( ALLOW_MULTIPLE_RUNS == 0 && RUN_COUNT > 1 )); then
    PASS=0
    REASONS+=("telemetry contains ${RUN_COUNT} run IDs; qualify one run at a time")
fi
if (( CRITICAL_ROWS > 0 )); then
    PASS=0
    REASONS+=("critical thermal state observed ${CRITICAL_ROWS} times")
fi
if (( ALLOW_SERIOUS == 0 && SERIOUS_ROWS > 0 )); then
    PASS=0
    REASONS+=("serious thermal state observed ${SERIOUS_ROWS} times")
fi
if (( $(awk -v actual="$CPU_P95" -v budget="$CPU_P95_BUDGET" 'BEGIN { print (actual > budget) ? 1 : 0 }') )); then
    PASS=0
    REASONS+=("CPU p95 ${CPU_P95}ms > ${CPU_P95_BUDGET}ms")
fi
if (( $(awk -v actual="$INTERVAL_P95" -v budget="$INTERVAL_P95_BUDGET" 'BEGIN { print (actual > budget) ? 1 : 0 }') )); then
    PASS=0
    REASONS+=("frame interval p95 ${INTERVAL_P95}ms > ${INTERVAL_P95_BUDGET}ms")
fi
if (( $(awk -v actual="$MEMORY_SLOPE" -v budget="$MEMORY_SLOPE_BUDGET" 'BEGIN { print (actual > budget) ? 1 : 0 }') )); then
    PASS=0
    REASONS+=("memory slope ${MEMORY_SLOPE}MB/min > ${MEMORY_SLOPE_BUDGET}MB/min")
fi
if (( REQUIRE_GPU == 1 && UNKNOWN_GPU_ROWS > 0 )); then
    PASS=0
    REASONS+=("${UNKNOWN_GPU_ROWS} valid rows have no GPU timestamp")
fi
if (( REQUIRE_GPU == 1 )) && (( $(awk -v actual="$GPU_P95" -v budget="$GPU_P95_BUDGET" 'BEGIN { print (actual > budget) ? 1 : 0 }') )); then
    PASS=0
    REASONS+=("GPU p95 ${GPU_P95}ms > ${GPU_P95_BUDGET}ms")
fi

{
    echo "ProjectMD sustained qualification report"
    echo "input=$INPUT"
    echo "result=$([[ $PASS -eq 1 ]] && echo PASS || echo FAIL)"
echo "target_fps=$TARGET_FPS"
echo "warmup_seconds=$(read_summary '.warmup_seconds')"
echo "run_id=$RUN_ID"
    echo "run_count=$RUN_COUNT"
    echo "scenario=$SCENARIO"
    echo "device_model=$DEVICE_MODEL"
    echo "os_version=$OS_VERSION"
    echo "total_rows=$TOTAL_ROWS"
echo "valid_rows=$VALID_ROWS"
echo "valid_rows_before_warmup=$(read_summary '.valid_rows_before_warmup')"
    echo "duration_seconds=$DURATION_SECONDS"
    echo "cpu_encode_p50_ms=$(read_summary '.cpu_encode_ms.p50 // "unknown"')"
    echo "cpu_encode_p95_ms=$CPU_P95"
    echo "cpu_encode_p99_ms=$(read_summary '.cpu_encode_ms.p99 // "unknown"')"
    echo "cpu_encode_p999_ms=$(read_summary '.cpu_encode_ms.p999 // "unknown"')"
    echo "gpu_p50_ms=$(read_summary '.gpu_ms.p50 // "unknown"')"
    echo "gpu_p95_ms=$GPU_P95"
    echo "gpu_p99_ms=$(read_summary '.gpu_ms.p99 // "unknown"')"
    echo "gpu_samples=$(read_summary '.gpu_ms.count')"
    echo "frame_interval_p50_ms=$(read_summary '.interval_ms.p50 // "unknown"')"
    echo "frame_interval_p95_ms=$INTERVAL_P95"
    echo "frame_interval_p99_ms=$(read_summary '.interval_ms.p99 // "unknown"')"
    echo "memory_min_mb=$(read_summary '.memory_mb.min // "unknown"')"
    echo "memory_max_mb=$(read_summary '.memory_mb.max // "unknown"')"
    echo "memory_slope_mb_per_min=$MEMORY_SLOPE"
    echo "thermal_serious_rows=$SERIOUS_ROWS"
    echo "thermal_critical_rows=$CRITICAL_ROWS"
    echo "unknown_gpu_rows=$UNKNOWN_GPU_ROWS"
    echo "command_errors=$COMMAND_ERRORS"
    echo "budgets.cpu_p95_ms=$CPU_P95_BUDGET"
    echo "budgets.gpu_p95_ms=$GPU_P95_BUDGET"
    echo "budgets.interval_p95_ms=$INTERVAL_P95_BUDGET"
    echo "budgets.memory_slope_mb_per_min=$MEMORY_SLOPE_BUDGET"
    if (( PASS == 1 )); then
        echo "reasons=none"
    else
        echo "reasons=${REASONS[*]}"
    fi
} | tee "$REPORT_PATH"

if (( PASS == 0 )); then
    exit 1
fi
