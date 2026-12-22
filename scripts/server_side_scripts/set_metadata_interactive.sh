#!/usr/bin/env bash
set -u
shopt -s nullglob
cd "$PWD" || exit 1

#Validate input
function check_for_input() {
  #Check if file names have been passed, if so work only those file names. Else,
  if [[ $# -gt 0 ]]; then
      files=( "$@" )
  else 
    #Create list of files based on directory
    files=( *.flac *.FLAC *.mp3 *.MP3 )
  fi 


  if [[ ${#files[@]} -eq 0 || ! -e "${files[0]}" ]]; then
      echo "No FLAC or MP3 files found."
      exit 1
  fi

  echo "Found these audio files in $(pwd):"
  for file in "${files[@]}"; do
    echo "$file"
  done
  echo
}


#Print details about all files 
function print_file_details() {
  local file="$1"
  local TYPE TITLE ARTIST ALBUM LABLE GENRE

  #Read file details 
  {
    read -r BITRATE
    read -r TITLE
    read -r ARTIST
    read -r ALBUM
    read -r LABLE
    read -r GENRE
  } < <(read_file "$file")
 
  #Print file details
  echo "=================================================="
  echo "FILE: $file"

  #Warn if bitrate is too low.
  if (( BITRATE < 320 )); then
   printf "\e[1;93mWARMING!!!!! Bitrate is too low. Bitrate: $BITRATE\e[0m\n"
  fi 
  
  printf "Title:  ${TITLE:-\e[31m[missing]\e[0m}\n"
  printf "Artist: ${ARTIST:-\e[31m[missing]\e[0m}\n"
  printf "Album:  ${ALBUM:-\e[31m[missing]\e[0m}\n"
  printf "Label:  ${LABLE:-\e[31m[missing]\e[0m}\n"
  printf "Genre:  ${GENRE:-\e[31m[missing]\e[0m}\n"
  echo
}

#Read file contents
function read_file() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  #If Flac, read flac file
  if [[ "$ext" == "flac" ]]; then
    read_flac "$file"
  elif [[ "$ext" == "mp3" ]]; then
    read_mp3 "$file"
  fi

}

#Read flac files
function read_flac() {
  #Read data 
  local file="$1"
  local BITRATE ARTIST ALBUM LABLE GENRE
  
  BITRATE="1000" #Placeholder, 
  TITLE=$(metaflac --show-tag=TITLE "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  ARTIST=$(metaflac --show-tag=ARTIST "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  ALBUM=$(metaflac --show-tag=ALBUM "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  LABLE=$(metaflac --show-tag=LABLE "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  GENRE=$(metaflac --show-tag=GENRE "$file" 2>/dev/null | head -n1 | cut -d= -f2-)

  #return results
  printf '%s\n' "$BITRATE" "$TITLE" "$ARTIST" "$ALBUM" "$LABLE" "$GENRE"
}

#Read mp3 flies
function read_mp3() {
  #Read data 
  local file="$1"
  local BITRATE TITLE ARTIST ALBUM LABLE GENRE

  BITRATE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/.*\[ *~*\([0-9]*\) kb\/s.*/\1/p' | head -n1)
  TITLE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^title: //p' | head -n1)
  ARTIST=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^artist: //p' | head -n1)
  ALBUM=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^album: //p' | head -n1)
  LABLE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^Publisher\/label: //p' | head -n1)
  GENRE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/.*genre: \(.*\) (id .*)/\1/p' | head -n1)

  #return results
  printf '%s\n' "$BITRATE" "$TITLE" "$ARTIST" "$ALBUM" "$LABLE" "$GENRE"
}

#Write metadata
function write_metadata() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  if [[ "$ext" == "flac" ]]; then
    write_metadata_flac "$file"
  elif [[ "$ext" == "mp3" ]]; then
    write_metadata_mp3 "$file"
  fi
}

#Write data to flac files
function write_metadata_flac() {
  local file="$1"
  local CANDIDATE_TITLE CANDIDATE_ARTIST CANDIDATE_ALBUM CANDIDATE_LABLE CANDIDATE_GENRE
  local -a args=()
  
  #Get canidate config
  {
    read -r CANDIDATE_TITLE
    read -r CANDIDATE_ARTIST
    read -r CANDIDATE_ALBUM
    read -r CANDIDATE_LABLE
    read -r CANDIDATE_GENRE
  } < <(build_canidate_config "$file")
 

  #Prepart to apply canidate config.
  args+=(--set-tag="TITLE=$CANDIDATE_TITLE")
  args+=(--set-tag="ARTIST=$CANDIDATE_ARTIST")
  args+=(--set-tag="ALBUMARTIST=$CANDIDATE_ARTIST")
  args+=(--set-tag="ALBUM=$CANDIDATE_ALBUM")
  args+=(--set-tag="LABLE=$CANDIDATE_LABLE")
  args+=(--set-tag="GENRE=$CANDIDATE_GENRE")

  #Remove existing metadata
  echo "Removing metadata from $file"
  metaflac --remove-all-tags "$file"

  #Apply candiate config
  echo "Applying metadata to $file"
  if (( ${#args[@]} > 0 )); then
      metaflac "${args[@]}" "$file"
  fi

  echo "File $file complete"
  echo 
}

function write_metadata_mp3() {
  local file="$1"
  local CANDIDATE_TITLE CANDIDATE_ARTIST CANDIDATE_ALBUM CANDIDATE_LABLE CANDIDATE_GENRE
  local -a args=()
  
  #Get canidate config
  {
    read -r CANDIDATE_TITLE
    read -r CANDIDATE_ARTIST
    read -r CANDIDATE_ALBUM
    read -r CANDIDATE_LABLE
    read -r CANDIDATE_GENRE
  } < <(build_canidate_config "$file")
 
  #Prepart to apply canidate config.
  args+=(--title="$CANDIDATE_TITLE")
  args+=(--artist="$CANDIDATE_ARTIST")
  args+=(--album-artist="$CANDIDATE_ARTIST")
  args+=(--album="$CANDIDATE_ALBUM")
  args+=(--publisher="$CANDIDATE_LABLE")
  args+=(--genre="$CANDIDATE_GENRE")

  #Remove existing metadata
  echo "Removing metadata from $file"
  eyeD3 --remove-all "$file" > /dev/null 2>&1 

  #Apply candiate config
  echo "Applying metadata to $file"
  if (( ${#args[@]} > 0 )); then
    eyeD3 --to-v2.3 "${args[@]}" "$file" > /dev/null 2>&1 
  fi

  echo "File $file complete"
  echo 
}

function build_canidate_config() {
  local file="$1"
  local TYPE TITLE ARTIST ALBUM LABLE GENRE CANDIDATE_TITLE CANDIDATE_ARTIST CANDIDATE_ALBUM CANDIDATE_LABLE CANDIDATE_GENRE

  #Get current metadata
  {
    read -r BITRATE
    read -r TITLE
    read -r ARTIST
    read -r ALBUM
    read -r LABLE
    read -r GENRE
  } < <(read_file "$file")
  
  #Set song title
  if [[ "${change_song_titles,,}" != "y" ]]; then
    echo "$file" >&2
    read -e -i "$TITLE" -rp "Song title: " CANDIDATE_TITLE
  else 
    CANDIDATE_TITLE=$TITLE
  fi

  #Set artist
  if [[ -n "${UPDATED_ARTIST:-}" ]]; then
    CANDIDATE_ARTIST=$UPDATED_ARTIST
  else
    CANDIDATE_ARTIST=$ARTIST
  fi 
  
  #Set album
  if [[ -n "${UPDATED_ALBUM:-}" ]]; then
    CANDIDATE_ALBUM=$UPDATED_ALBUM
  else
    CANDIDATE_ALBUM=$ALBUM
  fi
  
  #Set label
  if [[ -n "${UPDATED_LABLE:-}" ]]; then
    CANDIDATE_LABLE=$UPDATED_LABLE
  else 
    CANDIDATE_LABLE=$LABLE 
  fi

  #Set genre 
  if [[ -n "${UPDATED_GENRE:-}" ]]; then
    CANDIDATE_GENRE=$UPDATED_GENRE
  else 
    CANDIDATE_GENRE=$GENRE
  fi
  
  #Return results
  printf '%s\n' "$CANDIDATE_TITLE" "$CANDIDATE_ARTIST" "$CANDIDATE_ALBUM" "$CANDIDATE_LABLE" "$CANDIDATE_GENRE"
}

#Exit handler
function exit_handler() {
  echo "Program complete, exiting..."
  exit 0
}


####Run program
check_for_input "$@"

#Read existing metadata
for file in "${files[@]}"; do
  print_file_details "$file"
done

#Prompt if changes should be made.
read -rp "Accept current metadata? (y/n): " answer
if [[ "${answer,,}" != "n" ]]; then
  exit_handler
fi

#Prompt if Artist should be changed.
read -rp "Accept current artist? (y/n): " artist_answer
if [[ "${artist_answer,,}" != "y" ]]; then
  read -rp "Artist: " UPDATED_ARTIST 
fi

#Prompt if album should be changed.
read -rp "Accept current album? (y/n): " album_answer
if [[ "${album_answer,,}" != "y" ]]; then
  read -rp "Album: " UPDATED_ALBUM 
fi 

#Prompt if label should be changed.
read -rp "Accept current label? (y/n): " label_answer
if [[ "${label_answer,,}" != "y" ]]; then
  read -rp "Lable: " UPDATED_LABLE 
fi 

#Prompt if genre should be changed.
read -rp "Accept current genre? (y/n): " genre_answer
if [[ "${genre_answer,,}" != "y" ]]; then
  read -rp "Genre: " UPDATED_GENRE 
fi 

#Prompt if song names should be changed. 
read -rp "Accept song titles? (y/n): " change_song_titles

#Write data to files.
for file in "${files[@]}"; do
  write_metadata "$file"
done

#Read existing metadata
for file in "${files[@]}"; do
  print_file_details "$file"
done

exit_handler
