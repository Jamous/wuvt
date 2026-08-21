#!/bin/bash
# Ensure the script exits on errors
set -e

# Find the .csv file in the directory
csv_file=$(find . -maxdepth 1 -type f -name "*.csv" | head -n 1)

if [[ -z "$csv_file" ]]; then
  echo "No .csv file found in the current directory."
  exit 1
fi

# Name M3U
current_date=$(date +"%m%d%Y")
m3u_file="blues_after_hours_$current_date.m3u"

echo "#EXTM3U" > "$m3u_file"

sed 's/.*\(https:\/\/.*\)/\1/' "$csv_file" >> "$m3u_file"
