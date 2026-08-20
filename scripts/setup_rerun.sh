#!/bin/bash
#Grabs the .ogg file
#Prompts for file album name
#Converts file to mp3 at 12 minuite mark. This is seamless
#Sets this meta data file [album][n].mp3 `Jazzy J - [album]]n] - [album] - wuvt`

# Ensure the script exits on errors
set -e

# Find the .ogg file in the directory
ogg_file=$(find . -maxdepth 1 -type f -name "*.ogg" | head -n 1)

if [[ -z "$ogg_file" ]]; then
  echo "No .ogg file found in the current directory."
  exit 1
fi

# Hardcoded metadata
artist="Jazzy J"
label="wuvt"

# Prompt for the album name
read -p "Enter the album name: " album

# Duration for each mp3 segment (12 minutes in seconds)
segment_duration=$((12 * 60))

# Get the total duration of the .ogg file
total_duration=$(ffprobe -v error -show_entries format=duration \
  -of default=noprint_wrappers=1:nokey=1 "$ogg_file" | awk '{printf "%.0f\n", $1}')

if [[ -z "$total_duration" ]]; then
  echo "Could not determine the duration of the .ogg file."
  exit 1
fi

# Base name for output mp3 files
output_base="rerun"

# Counter for mp3 file numbering
counter=1
start_time=0

# Loop through the .ogg file and create 12-minute mp3 chunks with metadata
while [[ $start_time -lt $total_duration ]]; do
  output_file="${output_base}_${counter}.mp3"
  song="${album}_${counter}" # Song name based on album name and counter
  ffmpeg -v error -y -i "$ogg_file" -ss "$start_time" -t "$segment_duration" \
    -acodec libmp3lame \
    -metadata title="$song" \
    -metadata artist="$artist" \
    -metadata album="$album" \
    -metadata label="$label" \
    "$output_file"
  echo "Created $output_file with metadata: Title='$song', Artist='$artist', Album='$album', Label='$label'."
  
  start_time=$((start_time + segment_duration))
  counter=$((counter + 1))
done

echo "Conversion completed."
