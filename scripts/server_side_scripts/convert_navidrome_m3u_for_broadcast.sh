#!/bin/bash

set -euo pipefail

# ==========================================
# CONFIGURATION
# ==========================================

INPUT_M3U="/root/music/scripts/Jazz_121526.m3u"

# Where to copy the audio files
DEST_DIR="/var/www/wuvt/automation/121526"

# Base URL used in the generated M3U
BASE_URL="https://wuvt.mylilserver.net/automation/121526"

# Output playlist filename
OUTPUT_M3U="$DEST_DIR/playlist.m3u"

# ==========================================
# PROCESSING
# ==========================================

mkdir -p "$DEST_DIR"

# Temporary playlist
TEMP_M3U=$(mktemp)

trap 'rm -f "$TEMP_M3U"' EXIT

# URL encode filenames
urlencode() {
    local LC_ALL=C
    local input="$1"
    local output=""
    local char hex

    for ((i=0; i<${#input}; i++)); do
        char="${input:i:1}"

        case "$char" in
            [a-zA-Z0-9.~_-])
                output+="$char"
                ;;
            *)
                printf -v hex '%%%02X' "'$char"
                output+="$hex"
                ;;
        esac
    done

    printf '%s' "$output"
}

# Read playlist, discard comments, and process files
while IFS= read -r line || [[ -n "$line" ]]; do

    # Skip empty lines and comments
    [[ -z "$line" || "$line" == \#* ]] && continue

    # Remove leading slash from Navidrome path
    relative_path="${line#/}"

    # Build full source path
    source_file="/root/$relative_path"

    # Verify source file exists
    if [[ ! -f "$source_file" ]]; then
        echo "WARNING: File not found: $source_file" >&2
        continue
    fi

    # Get filename only
    filename=$(basename "$source_file")

    # Copy file into destination (no directories preserved)
    cp -f -- "$source_file" "$DEST_DIR/$filename"

    # Add URL to output playlist
    encoded_filename=$(urlencode "$filename")

    printf '%s/%s\n' "${BASE_URL%/}" "$encoded_filename" >> "$TEMP_M3U"

done < "$INPUT_M3U"

# Write final playlist
{
    echo "#EXTM3U"
    cat "$TEMP_M3U"
} > "$OUTPUT_M3U"

echo "=========================================="
echo "Conversion complete"
echo "Files copied to: $DEST_DIR"
echo "Playlist created: $OUTPUT_M3U"
echo "=========================================="

