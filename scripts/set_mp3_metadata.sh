#!/bin/bash

find . -maxdepth 1 -type f -name "*.mp3" -print0 |
while IFS= read -r -d '' file; do

    name="${file##*/}"
    name="${name%.mp3}"

    # Split filename into four fields
    artist=$(printf '%s\n' "$name" | sed 's/ - .*//')
    remainder=$(printf '%s\n' "$name" | sed 's/^[^-]* - //')

    title=$(printf '%s\n' "$remainder" | sed 's/ - .*//')
    remainder=$(printf '%s\n' "$remainder" | sed 's/^[^-]* - //')

    album=$(printf '%s\n' "$remainder" | sed 's/ - .*//')
    label=$(printf '%s\n' "$remainder" | sed 's/^[^-]* - //')

    # Trim leading/trailing whitespace
    artist=$(printf '%s' "$artist" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    title=$(printf '%s' "$title" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    album=$(printf '%s' "$album" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    label=$(printf '%s' "$label" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')

    # Collapse multiple spaces
    artist=$(printf '%s' "$artist" | sed 's/[[:space:]][[:space:]]*/ /g')
    title=$(printf '%s' "$title" | sed 's/[[:space:]][[:space:]]*/ /g')
    album=$(printf '%s' "$album" | sed 's/[[:space:]][[:space:]]*/ /g')
    label=$(printf '%s' "$label" | sed 's/[[:space:]][[:space:]]*/ /g')

    echo "$name"
    echo "  Artist: $artist"
    echo "  Title:  $title"
    echo "  Album:  $album"
    echo "  Label:  $label"
    echo

    tmp="${file%.mp3}.tmp.mp3"

    ffmpeg -hide_banner -loglevel error \
        -i "$file" \
        -map 0:a \
        -map_metadata -1 \
        -c:a copy \
        -metadata artist="$artist" \
        -metadata title="$title" \
        -metadata album="$album" \
        -metadata publisher="$label" \
        "$tmp"

    if [ $? -eq 0 ]; then
        mv "$tmp" "$file"
    else
        echo "ERROR processing: $file"
        rm -f "$tmp"
    fi

done
