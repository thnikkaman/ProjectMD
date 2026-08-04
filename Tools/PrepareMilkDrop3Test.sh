#!/bin/zsh
set -euo pipefail

archive_path="${1:-/Users/brian/Downloads/milkdrop3.zip}"
repo_root="${0:A:h:h}"
resource_root="$repo_root/Resources/Presets/MilkDrop3Test"

if [[ ! -f "$archive_path" ]]; then
    print -u2 "MilkDrop3 archive not found: $archive_path"
    exit 1
fi

if [[ -e "$resource_root" ]]; then
    chmod -R u+w "$resource_root" 2>/dev/null || true
    rm -rf "$resource_root"
fi
mkdir -p "$resource_root"

unzip -q "$archive_path" \
    'textures/*' 'sprites/*' 'shapes/*' 'waves/*' 'data/*' \
    'presets/MilkDrop2077.034 The Escargot 006f.milk' \
    'presets/MilkDrop2077.040 Sand Rose 3.milk' \
    'presets/MilkDrop2077.040 Sand Rose 7 BLACK.milk' \
    'presets/martin - the early universe - Milkdrop2077 ring5.milk' \
    'presets/MilkDrop2077 + bdrv + flexi - the glass bead game 004.milk' \
    'presets/martin - harmony of colours MilkDrop2077 rmx3.milk' \
    'presets/martin - space debris.milk' \
    'presets/MilkDrop2077.026 My Little Forest 001 Green.milk' \
    'presets/MilkDrop2077 vs martin + Stahlregen + Sprite.milk' \
    'presets/MilkDrop2077.R194.milk' \
    -d "$resource_root"

print "Prepared $(find "$resource_root/presets" -type f | wc -l | tr -d ' ') presets and $(find "$resource_root" -type f | wc -l | tr -d ' ') total dependent resources in $resource_root"
