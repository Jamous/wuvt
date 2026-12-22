
#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# Navidrome Automatic Playlist Builder
# ==========================================

BASE_URL="http://127.0.0.1:4533/rest"

TARGET=90
MAX_ARTIST=3
MAX_ALBUM=3
PAGE_SIZE=500

# ==========================================
# Dependencies
# ==========================================

for CMD in curl jq openssl md5sum shuf; do
    command -v "$CMD" >/dev/null 2>&1 || {
        echo "ERROR: Missing dependency: $CMD"
        exit 1
    }
done

# ==========================================
# Interactive Configuration
# ==========================================

echo "========================================"
echo "       Navidrome Playlist Builder"
echo "========================================"
echo

read -rp "Navidrome username: " USERNAME
read -rsp "Navidrome password: " PASSWORD
echo

read -rp "Genre (Blues/Jazz): " GENRE
read -rp "Playlist name: " PLAYLIST_NAME

if [[ -z "$USERNAME" || -z "$PASSWORD" ||
      -z "$GENRE" || -z "$PLAYLIST_NAME" ]]; then
    echo "ERROR: All fields are required."
    exit 1
fi

# ==========================================
# Authentication
# ==========================================

SALT=$(openssl rand -hex 12)
TOKEN=$(printf '%s%s' "$PASSWORD" "$SALT" |
        md5sum | cut -d' ' -f1)

unset PASSWORD

AUTH=(
    --data-urlencode "u=$USERNAME"
    --data-urlencode "t=$TOKEN"
    --data-urlencode "s=$SALT"
    --data-urlencode "v=1.16.1"
    --data-urlencode "c=navidrome-playlist-builder"
    --data-urlencode "f=json"
)

# ==========================================
# API Functions
# ==========================================

api_get() {
    local ENDPOINT="$1"
    shift

    curl -fsS --get \
        --connect-timeout 10 \
        --max-time 180 \
        "$BASE_URL/$ENDPOINT.view" \
        "${AUTH[@]}" "$@"
}

api_create_playlist() {
    curl -fsS \
        --connect-timeout 10 \
        --max-time 180 \
        --request POST \
        "$BASE_URL/createPlaylist.view" \
        "${AUTH[@]}" "$@"
}

check_response() {
    local RESPONSE="$1"

    if ! jq -e \
        '.["subsonic-response"].status == "ok"' \
        >/dev/null 2>&1 <<< "$RESPONSE"; then

        echo "ERROR: Navidrome API request failed."
        jq '.' <<< "$RESPONSE" 2>/dev/null || echo "$RESPONSE"
        exit 1
    fi
}

# ==========================================
# Connect to Navidrome
# ==========================================

echo
echo "[1/7] Connecting to Navidrome..."

DATA=$(api_get ping)
check_response "$DATA"

echo "      Connected successfully."

# ==========================================
# Retrieve Existing Playlists
# ==========================================

echo
echo "[2/7] Checking existing playlists..."

PLAYLISTS=$(api_get getPlaylists)
check_response "$PLAYLISTS"

# Prevent duplicate playlist names

if jq -e --arg name "$PLAYLIST_NAME" '
    (.["subsonic-response"].playlists.playlist // [])
    | if type == "array" then . else [.] end
    | any(.[]; .name == $name)
' >/dev/null <<< "$PLAYLISTS"; then
    echo
    echo "ERROR: A playlist with that name already exists."
    echo "Playlist: $PLAYLIST_NAME"
    exit 1
fi

declare -A EXISTING=()

mapfile -t PLAYLIST_IDS < <(
    jq -r '
        (.["subsonic-response"].playlists.playlist // [])
        | if type == "array" then .[] else . end
        | .id // empty
    ' <<< "$PLAYLISTS"
)

for PID in "${PLAYLIST_IDS[@]}"; do

    DATA=$(api_get getPlaylist \
        --data-urlencode "id=$PID")

    check_response "$DATA"

    while IFS= read -r SID; do
        [[ -n "$SID" ]] && EXISTING["$SID"]=1
    done < <(
        jq -r '
            (.["subsonic-response"].playlist.entry // [])
            | if type == "array" then .[] else . end
            | .id // empty
        ' <<< "$DATA"
    )

done

echo "      Existing playlists: ${#PLAYLIST_IDS[@]}"
echo "      Previously used songs: ${#EXISTING[@]}"

# ==========================================
# Retrieve Library and Match Genre
# ==========================================

echo
echo "[3/7] Scanning music library for genre: $GENRE"

SONGS=()
OFFSET=0
TOTAL_SCANNED=0

while true; do

    DATA=$(api_get search3 \
        --data-urlencode "query=" \
        --data-urlencode "artistCount=0" \
        --data-urlencode "albumCount=0" \
        --data-urlencode "songCount=$PAGE_SIZE" \
        --data-urlencode "songOffset=$OFFSET")

    check_response "$DATA"

    PAGE_COUNT=$(jq '
        (.["subsonic-response"].searchResult3.song // [])
        | if type == "array" then length
          elif type == "object" then 1
          else 0 end
    ' <<< "$DATA")

    if (( PAGE_COUNT == 0 )); then
        break
    fi

    TOTAL_SCANNED=$((TOTAL_SCANNED + PAGE_COUNT))

    mapfile -t MATCHED_PAGE < <(
        jq -c --arg genre "$GENRE" '
            def norm:
                ascii_downcase
                | gsub("^\\s+|\\s+$"; "");

            def genre_values:
                (
                    [
                        .genres[]?
                        | if type == "object"
                          then (.name // "")
                          else tostring
                          end
                    ]
                    +
                    [(.genre // "") | tostring]
                )
                | map(split(";")[])
                | map(norm);

            select(
                genre_values
                | any(. == ($genre | norm))
            )
        ' < <(
            jq -c '
                (.["subsonic-response"].searchResult3.song // [])
                | if type == "array" then .[] else . end
            ' <<< "$DATA"
        )
    )

    SONGS+=("${MATCHED_PAGE[@]}")

    echo "      Scanned $TOTAL_SCANNED tracks; found ${#SONGS[@]} matching."

    if (( PAGE_COUNT < PAGE_SIZE )); then
        break
    fi

    OFFSET=$((OFFSET + PAGE_SIZE))

done

echo
echo "      Total library tracks: $TOTAL_SCANNED"
echo "      Matching genre: ${#SONGS[@]}"

if (( ${#SONGS[@]} == 0 )); then
    echo "ERROR: No tracks found for genre: $GENRE"
    exit 1
fi

# ==========================================
# Randomize Candidates
# ==========================================

echo
echo "[4/7] Randomizing eligible tracks..."

mapfile -t SHUFFLED < <(
    printf '%s\n' "${SONGS[@]}" | shuf
)

# ==========================================
# Select Tracks
# ==========================================

echo
echo "[5/7] Building playlist..."

declare -A ARTISTS=()
declare -A ALBUMS=()

SELECTED=()
SELECTED_INFO=()

for SONG in "${SHUFFLED[@]}"; do

    SID=$(jq -r '.id' <<< "$SONG")

    # Exclude songs already in any existing playlist
    [[ -n "${EXISTING[$SID]:-}" ]] && continue

    # Prefer stable Navidrome artist ID
    ARTIST=$(jq -r '
        if (.artistId // "") != ""
        then .artistId
        else "name:" + (.artist // "Unknown Artist")
        end
    ' <<< "$SONG")

    # Prefer stable Navidrome album ID
    ALBUM=$(jq -r '
        if (.albumId // "") != ""
        then .albumId
        else
            "name:" +
            (.albumArtist // .artist // "Unknown Artist") +
            "::" +
            (.album // "Unknown Album")
        end
    ' <<< "$SONG")

    ARTIST_COUNT=${ARTISTS[$ARTIST]:-0}
    ALBUM_COUNT=${ALBUMS[$ALBUM]:-0}

    # Independent artist and album limits
    (( ARTIST_COUNT < MAX_ARTIST )) || continue
    (( ALBUM_COUNT < MAX_ALBUM )) || continue

    SELECTED+=("$SID")
    SELECTED_INFO+=("$SONG")

    ARTISTS["$ARTIST"]=$((ARTIST_COUNT + 1))
    ALBUMS["$ALBUM"]=$((ALBUM_COUNT + 1))

    # Stop at maximum target
    if (( ${#SELECTED[@]} >= TARGET )); then
        break
    fi

done

# ==========================================
# Validate Selection
# ==========================================

echo
echo "      Selected: ${#SELECTED[@]} / $TARGET"

if (( ${#SELECTED[@]} == 0 )); then
    echo
    echo "ERROR: No eligible tracks found."
    echo "No playlist was created."
    exit 1
fi

if (( ${#SELECTED[@]} < TARGET )); then
    echo
    echo "NOTICE: Only ${#SELECTED[@]} eligible tracks found."
    echo "Maximum target: $TARGET"
    echo "You can finish the playlist manually."
fi

# ==========================================
# Display Proposed Playlist
# ==========================================

echo
echo "[6/7] Proposed playlist"
echo "========================================"

for i in "${!SELECTED_INFO[@]}"; do

    SONG="${SELECTED_INFO[$i]}"

    TITLE=$(jq -r '.title // "Unknown Title"' <<< "$SONG")
    ARTIST=$(jq -r '.artist // "Unknown Artist"' <<< "$SONG")
    ALBUM=$(jq -r '.album // "Unknown Album"' <<< "$SONG")

    printf "%3d. %-35s | %-25s | %s\n" \
        "$((i + 1))" "$TITLE" "$ARTIST" "$ALBUM"

done

echo "========================================"
echo "Songs:   ${#SELECTED[@]} / $TARGET maximum"
echo "Artists: ${#ARTISTS[@]}"
echo "Albums:  ${#ALBUMS[@]}"
echo "========================================"

# ==========================================
# Confirm and Create Playlist
# ==========================================

echo
read -rp "Create this playlist? [y/N]: " CONFIRM

if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "Cancelled. Nothing was created."
    exit 0
fi

echo
echo "[7/7] Creating Navidrome playlist..."

CREATE_ARGS=(
    --data-urlencode "name=$PLAYLIST_NAME"
)

for SID in "${SELECTED[@]}"; do
    CREATE_ARGS+=(--data-urlencode "songId=$SID")
done

RESULT=$(api_create_playlist "${CREATE_ARGS[@]}")

check_response "$RESULT"

echo
echo "========================================"
echo "       PLAYLIST CREATED SUCCESSFULLY"
echo "========================================"
echo "Name:   $PLAYLIST_NAME"
echo "Genre:  $GENRE"
echo "Songs:  ${#SELECTED[@]} / $TARGET"
echo "========================================"

