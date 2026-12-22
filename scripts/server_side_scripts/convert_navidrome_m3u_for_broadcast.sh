#!/bin/bash

set -euo pipefail

# ==========================================
# CONFIGURATION
# ==========================================

INPUT_M3U="/root/playlist_setup/Jazz_12_22_26.m3u"

# Where to copy the audio files
DEST_DIR="/var/www/wuvt/automation/122226"

# Base URL used in the generated M3U
BASE_URL="https://wuvt.mylilserver.net/automation/122226"

# Output playlist filename
OUTPUT_M3U="$DEST_DIR/playlist.m3u"

# MP3 encoding settings
MP3_BITRATE="320k"

# ==========================================
# DEPENDENCIES
# ==========================================

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "ERROR: ffmpeg is not installed."
    exit 1
fi

# ==========================================
# PROCESSING
# ==========================================

mkdir -p "$DEST_DIR"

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

# ==========================================
# PROCESS PLAYLIST
# ==========================================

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

    # Get filename and extension
    filename=$(basename "$source_file")
    extension="${filename##*.}"

    # Case-insensitive extension check
    if [[ "${extension,,}" == "flac" ]]; then

        # Build MP3 filename
        mp3_filename="${filename%.*}.mp3"

        echo "Converting FLAC: $filename"

        # Convert directly from original into destination
        # Original FLAC remains untouched
        ffmpeg -nostdin -hide_banner -loglevel error \
            -i "$source_file" \
            -map 0:a:0 \
            -map_metadata 0 \
            -codec:a libmp3lame \
            -b:a "$MP3_BITRATE" \
            -id3v2_version 3 \
            -write_id3v1 1 \
            "$DEST_DIR/$mp3_filename"

        filename="$mp3_filename"

    else

        # Non-FLAC files are copied unchanged
        echo "Copying: $filename"

        cp -f -- "$source_file" "$DEST_DIR/$filename"

    fi

    # Add URL to output playlist
    encoded_filename=$(urlencode "$filename")

    printf '%s/%s\n' "${BASE_URL%/}" "$encoded_filename" >> "$TEMP_M3U"

done < "$INPUT_M3U"

# ==========================================
# WRITE FINAL PLAYLIST
# ==========================================

{
    echo "#EXTM3U"
    cat "$TEMP_M3U"
} > "$OUTPUT_M3U"

echo "=========================================="
echo "Conversion complete"
echo "Files processed: $DEST_DIR"
echo "Playlist created: $OUTPUT_M3U"
echo "MP3 bitrate: $MP3_BITRATE"
echo "==========================================" 
