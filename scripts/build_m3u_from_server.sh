#!/bin/bash

# Name M3U
current_date=$(date +"%m%d%Y")
m3u_file="automated_jazzyj_$current_date.m3u"


BASE_URL="https://wuvt.mylilserver.net/automation"

{
    echo "#EXTM3U"

    find . -type f -iname '*.mp3' -print0 |
        sort -z -V |
        while IFS= read -r -d '' file; do
            relative="${file#./}"
            encoded=$(printf '%s' "$relative" | perl -MURI::Escape -ne 'print uri_escape($_, "^A-Za-z0-9\-_.~/")')
            printf '%s/%s\n' "$BASE_URL" "$encoded"
        done
} > $m3u_file
