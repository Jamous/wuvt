#!/bin/bash

shopt -s nullglob

for f in *.mp3; do
    metadata=$(eyeD3 "$f" 2>/dev/null)

    artist=$(echo "$metadata" | awk -F': ' '/^artist:/ {print $2; exit}')
    title=$(echo "$metadata" | awk -F': ' '/^title:/ {print $2; exit}')
    album=$(echo "$metadata" | awk -F': ' '/^album:/ {print $2; exit}')
    label=$(echo "$metadata" | awk -F': ' '/^Publisher\/label:/ {print $2; exit}')

    printf '%s, Artist: %s, Song: %s, Album: %s, Label: %s\n\n' \
        "$f" "${artist:-Unknown}" "${title:-Unknown}" \
        "${album:-Unknown}" "${label:-Unknown}"
done
