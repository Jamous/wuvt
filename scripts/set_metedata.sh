#!/bin/bash

shopt -s nullglob

for f in *.mp3; do
  name="${f%.mp3}"

  # Properly split on " - "
  mapfile -t parts < <(awk -F ' - ' '{for(i=1;i<=NF;i++) print $i}' <<< "$name")

  # Require exactly 4 fields
  if [[ ${#parts[@]} -ne 4 ]]; then
    echo "Skipping: $f"
    continue
  fi

  artist="${parts[0]}"
  title="${parts[1]}"
  album="${parts[2]}"
  label="${parts[3]}"

  echo "Tagging: $f"
  echo "  Artist: $artist"
  echo "  Title : $title"
  echo "  Album : $album"
  echo "  Label : $label"

  eyeD3 --remove-all "$f"

  eyeD3 \
    --to-v2.4 \
    --artist "$artist" \
    --title "$title" \
    --album "$album" \
    --publisher "$label" \
    "$f"

done
