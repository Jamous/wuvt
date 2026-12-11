#!/usr/bin/env bash
set -u
shopt -s nullglob
cd "$PWD" || exit 1

#Validate input
function check_for_input() {
  files=( *.flac *.FLAC *.mp3 *.MP3 )

  if [[ ${#files[@]} -eq 0 ]]; then
      echo "No FLAC or MP3 files found."
      exit 1
  fi

  echo "Found ${#files[@]} audio files in $(pwd)"
  echo
}

#Handle each input
function read_files() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  echo "=================================================="
  echo "FILE: $file"

  # Read existing title
  if [[ "$ext" == "flac" ]]; then
    read_flac
  else
    read_mp3
  fi

  printf "Title:  ${TITLE:-\e[31m[missing]\e[0m}\n"
  printf "Artist: ${CURRENT_ARTIST:-\e[31m[missing]\e[0m}\n"
  printf "Album:  ${CURRENT_ALBUM:-\e[31m[missing]\e[0m}\n"
  printf "Label:  ${CURRENT_LABEL:-\e[31m[missing]\e[0m}\n"
  printf "Genre:  ${CURRENT_GENRE:-\e[31m[missing]\e[0m}\n"
  echo

}

#Read flac files
function read_flac() {
  TITLE=$(metaflac --show-tag=TITLE "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  CURRENT_ARTIST=$(metaflac --show-tag=ARTIST "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  CURRENT_ALBUM=$(metaflac --show-tag=ALBUM "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  CURRENT_LABEL=$(metaflac --show-tag=LABEL "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
  CURRENT_GENRE=$(metaflac --show-tag=GENRE "$file" 2>/dev/null | head -n1 | cut -d= -f2-)
}

#Read mp3 flies
function read_mp3() {
  TITLE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^title: //p' | head -n1)
  CURRENT_ARTIST=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^artist: //p' | head -n1)
  CURRENT_ALBUM=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^album: //p' | head -n1)
  CURRENT_LABEL=$(eyeD3 "$file" 2>/dev/null | sed -n 's/^Publisher\/label: //p' | head -n1)
  CURRENT_GENRE=$(eyeD3 "$file" 2>/dev/null | sed -n 's/.*genre: \(.*\) (id .*)/\1/p' | head -n1)
}

#Get Album, Arist and Label data
function get_metadata() {
  read -rp "Artist: " ARTIST
  read -rp "Album:  " ALBUM
  read -rp "Label:  " LABEL
}

#Get the song name
function get_song_name() {
  local filename="$1"
  local default_title="${filename%.*}"

  read -e -i "$default_title" -rp "Song title: " TITLE
}

#Convert mp3 to ID3v2.4
function convert_mp3() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  if [[ "$ext" == "mp3" ]]; then
    eyeD3 --to-v2.4 "$file" >/dev/null 2>&1
  fi
}

#Set metadata 
function apply_canidate_config() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  if [[ "$ext" == "flac" ]]; then
    set_metadata_flac "$file"
  else
    set_metadata_mp3 "$file"
  fi
}

# Only set metadata that exists
function set_metadata_flac() {
  local file="$1"
  local -a args=()

  if [[ -n "${CANDIDATE_ARTIST:-}" ]]; then
    args+=(--remove-tag=ARTIST)
    args+=(--set-tag="ARTIST=$CANDIDATE_ARTIST")
  fi 

  if [[ -n "${CANDIDATE_ALBUM:-}" ]]; then
    args+=(--remove-tag=ALBUM)
    args+=(--set-tag="ALBUM=$CANDIDATE_ALBUM")
  fi

  if [[ -n "${CANDIDATE_LABEL:-}" ]]; then
    args+=(--remove-tag=LABEL)
    args+=(--set-tag="LABEL=$CANDIDATE_LABEL")
  fi

  if [[ -n "${CANDIDATE_GENRE:-}" ]]; then
    args+=(--remove-tag=GENRE)
    args+=(--set-tag="GENRE=$CANDIDATE_GENRE")
  fi

  # Apply changes
  if (( ${#args[@]} > 0 )); then
      metaflac "${args[@]}" "$file"
  fi
}

# Only set metadata that exists
function set_metadata_mp3() {
  local file="$1"
  local -a args=()

  if [[ -n "${CANDIDATE_ALBUM:-}" ]]; then
    args+=(--artist "$CANDIDATE_ALBUM")
  fi 

  if [[ -n "${CANDIDATE_LABEL:-}" ]]; then
    args+=(--publisher "$CANDIDATE_LABEL")
  fi 

  if [[ -n "${CANDIDATE_GENRE:-}" ]]; then
    arts+=(--genre "$CANDIDATE_GENRE")
  fi 

  # Apply changes
  if (( ${#args[@]} > 0 )); then
      eyeD3 "${args[@]}" "$file" > /dev/null
  fi
}

#Set song title  
function set_title() {
  local file="$1"
  local ext="${file##*.}"
  ext="${ext,,}"

  if [[ "$ext" == "flac" ]]; then
    metaflac --remove-tag=TITLE --set-tag="TITLE=$TITLE" "$file"
  else
    eyeD3 --title "$TITLE" "$file" > /dev/null
  fi
}

#Exit handler
function exit_handler() {
  echo "Program complete, exiting..."
  exit 0
}

####Run program
check_for_input

#Read existing metadata
for file in "${files[@]}"; do
  read_files "$file"
done

#Prompt if changes should be made.
read -rp "Accept current metadata? (y/n): " answer
if [[ "${answer,,}" != "n" ]]; then
  exit_handler
fi

#Prompt if Artist should be changed.
read -rp "Accept current artist? ($CURRENT_ARTIST) (y/n): " artist_answer
if [[ "${artist_answer,,}" != "y" ]]; then
  read -rp "Artist: " CANDIDATE_ARTIST 
fi

#Prompt if album should be changed.
read -rp "Accept current album? ($CURRENT_ALBUM) (y/n): " album_answer
if [[ "${album_answer,,}" != "y" ]]; then
  read -rp "Album: " CANDIDATE_ALBUM 
fi 

#Prompt if label should be changed.
read -rp "Accept current label? ($CURRENT_LABEL) (y/n): " label_answer
if [[ "${label_answer,,}" != "y" ]]; then
  read -rp "Lable: " CANDIDATE_LABEL 
fi 

#Prompt if genre should be changed.
read -rp "Accept current genra? ($CURRENT_GENRE) (y/n): " genre_answer
if [[ "${genre_answer,,}" != "y" ]]; then
  read -rp "Genre: " CANDIDATE_GENRE 
fi 

#Convert mp3 files to ID3v2.4
echo -e "Preparing metadtat for writing...\n"
for file in "${files[@]}"; do
  convert_mp3 "$file"
done

#If file names should be changed, iterate through those one at a time. Otherwise, apply canidate config
read -rp "Accept song titles? (y/n): " song_answer
if [[ "${song_answer,,}" != "y" ]]; then
  for file in "${files[@]}"; do
    #Get the song name
    get_song_name "$file"
    
    #Set song title
    echo -e "Applying canidate config to $file\n"
    set_title "$file"
    apply_canidate_config "$file"
  done
else 
  #apply canidate config
  echo "Applying canidate config to all files"
  for file in "${files[@]}"; do
    apply_canidate_config "$file"
  done
fi

#Read resutls
for file in "${files[@]}"; do
  read_files "$file"
done

exit_handler
