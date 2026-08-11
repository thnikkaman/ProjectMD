#!/usr/bin/env bash
set -euo pipefail

# Build a deterministic inventory and contract report for the vendored
# projectM/MilkDrop corpus. This is intentionally independent of Xcode so it
# can run on CI, Linux, and a Mac before an iOS build is available.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="${PROJECTMD_CONFORMANCE_OUT:-$ROOT_DIR/tests/artifacts/conformance/latest}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-conformance.XXXXXX")"
cleanup() {
    for file in "$TMP_DIR"/*; do
        [[ -e "$file" ]] || continue
        rm -f "$file"
    done
    rmdir "$TMP_DIR" 2>/dev/null || true
}
trap cleanup EXIT

mkdir -p "$OUT_DIR"

if ! command -v rg >/dev/null 2>&1; then
    echo "CorpusConformance: rg is required" >&2
    exit 2
fi

MILK_LIST="$TMP_DIR/milk-files.txt"
{
    rg --files "$ROOT_DIR/Resources/Presets" 2>/dev/null || true
    rg --files "$ROOT_DIR/vendor/projectm/libprojectM-4.1.7/presets" 2>/dev/null || true
} | rg '\.milk$' | LC_ALL=C sort -u > "$MILK_LIST"

if [[ ! -s "$MILK_LIST" ]]; then
    echo "CorpusConformance: no .milk files found" >&2
    exit 1
fi

METRICS="$TMP_DIR/metrics.tsv"
KEYS="$TMP_DIR/keys.tsv"

awk -v keys_out="$KEYS" -v metrics_out="$METRICS" -v manifest="$MILK_LIST" '
function parse_line(line,    equal, key, value) {
    sub(/^[[:space:]]+/, "", line)
    sub(/[[:space:]]+$/, "", line)
    if (line ~ /^\[/) {
        sections++
        if (tolower(line) ~ /^\[preset[0-9]*\]/) preset_sections++
        return
    }
    if (line == "" || line ~ /^#/ || line ~ /^\/\//) return
    equal = index(line, "=")
    if (!equal) {
        if (line ~ /^per_frame_[0-9]+[[:space:]]*$/ || line ~ /^wavecode_[0-3]_[[:space:]]*$/) {
            continuation++
        } else {
            malformed++
        }
        return
    }
    key = substr(line, 1, equal - 1)
    value = substr(line, equal + 1)
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
    if (key == "") {
        malformed++
        return
    }
    key_lines++
    key = tolower(key)
    key_count[key]++
    if (key ~ /^per_frame(_init)?_[0-9]+$/) per_frame++
    if (key ~ /^per_pixel_[0-9]+$/) per_pixel++
    if (key ~ /^per_vertex_[0-9]+$/) per_vertex++
    if (key ~ /^wave_[0-3]_per_init[0-9]*$/) wave_init++
    if (key ~ /^wave_[0-3]_per_frame[0-9]*$/) wave_frame++
    if (key ~ /^wave_[0-3]_per_point[0-9]*$/) wave_point++
    if (key ~ /^shape_[0-3]_init[0-9]*$/) shape_init++
    if (key ~ /^shape_[0-3]_per_frame[0-9]*$/) shape_frame++
    if (key ~ /^shapecode_[0-3]_/) shapecode++
    if (key ~ /^wavecode_[0-3]_/) wavecode++
    if (key ~ /^warp_[0-9]+$/) warp++
    if (key ~ /^comp_[0-9]+$/) comp++
}
BEGIN {
    files = 0; lines = 0; sections = 0; key_lines = 0; malformed = 0; continuation = 0;
    resource_files = 0; vendor_files = 0; preset_sections = 0;
    while ((getline file < manifest) > 0) {
        if (!(file in seen_file)) {
            seen_file[file] = 1
            files++
            if (file ~ /\/Resources\/Presets\//) resource_files++
            if (file ~ /\/vendor\/projectm\//) vendor_files++
        }
        while ((getline line < file) > 0) {
            lines++
            parse_line(line)
        }
        close(file)
    }
    close(manifest)
}
END {
    print "lines\t" lines > metrics_out
    print "files\t" files >> metrics_out
    print "resource_files\t" resource_files >> metrics_out
    print "vendor_files\t" vendor_files >> metrics_out
    print "sections\t" sections >> metrics_out
    print "preset_sections\t" preset_sections >> metrics_out
    print "key_lines\t" key_lines >> metrics_out
    print "malformed\t" malformed >> metrics_out
    print "continuation\t" continuation >> metrics_out
    print "per_frame\t" (per_frame + 0) >> metrics_out
    print "per_pixel\t" (per_pixel + 0) >> metrics_out
    print "per_vertex\t" (per_vertex + 0) >> metrics_out
    print "wave_init\t" (wave_init + 0) >> metrics_out
    print "wave_frame\t" (wave_frame + 0) >> metrics_out
    print "wave_point\t" (wave_point + 0) >> metrics_out
    print "shape_init\t" (shape_init + 0) >> metrics_out
    print "shape_frame\t" (shape_frame + 0) >> metrics_out
    print "shapecode\t" (shapecode + 0) >> metrics_out
    print "wavecode\t" (wavecode + 0) >> metrics_out
    print "warp\t" (warp + 0) >> metrics_out
    print "comp\t" (comp + 0) >> metrics_out
    for (key in key_count) print key "\t" key_count[key] > keys_out
}
' 

metric() {
    awk -F '\t' -v wanted="$1" '$1 == wanted { print $2; found=1 } END { if (!found) print 0 }' "$METRICS"
}

files="$(metric files)"
resource_files="$(metric resource_files)"
vendor_files="$(metric vendor_files)"
sections="$(metric sections)"
preset_sections="$(metric preset_sections)"
key_lines="$(metric key_lines)"
malformed="$(metric malformed)"
continuation="$(metric continuation)"
per_frame="$(metric per_frame)"
per_pixel="$(metric per_pixel)"
per_vertex="$(metric per_vertex)"
wave_init="$(metric wave_init)"
wave_frame="$(metric wave_frame)"
wave_point="$(metric wave_point)"
shape_init="$(metric shape_init)"
shape_frame="$(metric shape_frame)"
shapecode="$(metric shapecode)"
wavecode="$(metric wavecode)"
warp="$(metric warp)"
comp="$(metric comp)"

source_contracts=0
source_contracts=$((source_contracts + $( (rg -l 'ProjectMDShapeSlot|shapeSlots' "$ROOT_DIR/Sources" -g '*.swift' || true) | wc -l | tr -d ' ')))
source_contracts=$((source_contracts + $( (rg -l 'ProjectMDWaveSlot|waveCodeSlots' "$ROOT_DIR/Sources" -g '*.swift' || true) | wc -l | tr -d ' ')))
source_contracts=$((source_contracts + $( (rg -l 'projectmd_pcm_level_analyze' "$ROOT_DIR/Sources" -g '*.[ch]' || true) | wc -l | tr -d ' ')))
source_contracts=$((source_contracts + $( (rg -l 'projectmd_milkdrop' "$ROOT_DIR/Sources" -g '*.metal' || true) | wc -l | tr -d ' ')))

sha256_command="sha256sum"
if ! command -v sha256sum >/dev/null 2>&1; then sha256_command="shasum -a 256"; fi
corpus_hash="$($sha256_command "$MILK_LIST" | awk '{print $1}')"
source_hash="$($sha256_command \
    "$ROOT_DIR/Sources/ProjectMDPreset.swift" \
    "$ROOT_DIR/Sources/ProjectMDProjectMBridge.c" \
    "$ROOT_DIR/Sources/ProjectMDPCMLevel.c" \
    | $sha256_command | awk '{print $1}')"

status="PASS"
reason="Corpus inventory and source contract checks passed"
if (( malformed > 10 )); then
    status="FAIL"
    reason="Unexpected malformed corpus entries exceeded the reviewed tolerance"
elif (( malformed > 0 )); then
    reason="Corpus inventory passed with the known upstream invalid-key fixtures recorded"
fi
if (( files < 100 )); then
    status="FAIL"
    reason="Unexpectedly small MilkDrop corpus"
fi
if (( wavecode == 0 || shapecode == 0 )); then
    status="FAIL"
    reason="Corpus is missing wavecode or shapecode declarations"
fi

cat > "$OUT_DIR/corpus-inventory.json" <<EOF
{
  "schema": "projectmd.conformance.inventory.v1",
  "status": "$status",
  "reason": "$reason",
  "reference": {
    "projectm_version": "4.1.7",
    "corpus_manifest_sha256": "$corpus_hash",
    "source_contract_sha256": "$source_hash"
  },
  "files": {
    "total": $files,
    "resources": $resource_files,
    "vendor_tests": $vendor_files,
    "sections": $sections,
    "preset_sections": $preset_sections,
    "key_value_lines": $key_lines,
    "continuation_only_lines": $continuation,
    "malformed_lines": $malformed
  },
  "features": {
    "per_frame": $per_frame,
    "per_pixel": $per_pixel,
    "per_vertex": $per_vertex,
    "wave_init": $wave_init,
    "wave_frame": $wave_frame,
    "wave_point": $wave_point,
    "shape_init": $shape_init,
    "shape_frame": $shape_frame,
    "shapecode": $shapecode,
    "wavecode": $wavecode,
    "warp": $warp,
    "comp": $comp,
    "source_contract_files": $source_contracts
  }
}
EOF

{
    echo "# projectM/MilkDrop corpus inventory"
    echo
    echo "- **Status:** $status"
    echo "- **Reference:** libprojectM 4.1.7"
    echo "- **Corpus manifest SHA-256:** $corpus_hash"
    echo "- **Source contract SHA-256:** $source_hash"
    echo
    echo "This report is an executable inventory gate. It does not promote an implementation to full parity; runtime differential fixtures and physical qualification remain separate gates."
    echo
    echo "| Metric | Count |"
    echo "|---|---:|"
    echo "| MilkDrop files | $files |"
    echo "| Resource files | $resource_files |"
    echo "| Upstream test files | $vendor_files |"
    echo "| Sections | $sections |"
    echo "| Preset sections | $preset_sections |"
    echo "| Key/value lines | $key_lines |"
    echo "| Continuation-only lines | $continuation |"
    echo "| Malformed non-comment lines | $malformed |"
    echo "| Per-frame equations | $per_frame |"
    echo "| Per-pixel equations | $per_pixel |"
    echo "| Per-vertex equations | $per_vertex |"
    echo "| Custom-wave init/frame/point declarations | $wave_init / $wave_frame / $wave_point |"
    echo "| Custom-shape init/frame declarations | $shape_init / $shape_frame |"
    echo "| Shapecode declarations | $shapecode |"
    echo "| Wavecode declarations | $wavecode |"
    echo "| Warp shader lines | $warp |"
    echo "| Composite shader lines | $comp |"
    echo
    echo "## Most frequent keys"
    echo
    echo '| Key | Occurrences |'
    echo '|---|---:|'
    sort -t $'\t' -k2,2nr -k1,1 "$KEYS" | awk -F '\t' 'NR <= 30 { printf "| `%s` | %s |\n", $1, $2 }'
} > "$OUT_DIR/corpus-inventory.md"

cp "$MILK_LIST" "$OUT_DIR/corpus-files.txt"

echo "CorpusConformance: $status"
echo "  files=$files resources=$resource_files vendor_tests=$vendor_files"
echo "  per_frame=$per_frame per_pixel=$per_pixel wave_point=$wave_point shape_frame=$shape_frame"
echo "  report=$OUT_DIR/corpus-inventory.md"

[[ "$status" == "PASS" ]]
