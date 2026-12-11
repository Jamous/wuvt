#!/bin/bash
## Ensure the script exits on errors
set -e

## Find the .ogg file in the directory
full_ogg_file=$(find . -maxdepth 1 -type f -name "*.ogg" | head -n 1)

if [[ -z "$full_ogg_file" ]]; then
  echo "No .ogg file found in the current directory."
  exit 1
fi
echo "Found file $full_ogg_file"

## Get date from filename
ogg_file_part=${full_ogg_file#*_}        # remove prefix
ogg_file=${ogg_file_part%.ogg}       # remove -15_00.ogg

IFS='-' read -r year month day <<< "$ogg_file"

## Set metadata 
song="Blues After Hours $month/$day/$year"
artist="Jazzy J"
label="wuvt"

## Apply metadata
echo "Applying name as $song"
vorbiscomment -w -t "TITLE=$song" -t "ALBUM=$song" -t "ARTIST=$artist" -t "ORGANIZATION=$label" "$full_ogg_file"

## Rename file
new_ogg_file=blues_after_hours_$month-$day-$year.ogg
echo "Renaming file $full_ogg_file $new_ogg_file"
mv $full_ogg_file $new_ogg_file

## Move to r620 and backup folder
echo "Moving $new_ogg_file to r620"
scp $new_ogg_file root@216.252.192.207:/var/www/wuvt/$year/
mv $new_ogg_file ~/OneDrive/wuvt/archive/

echo "complete"
