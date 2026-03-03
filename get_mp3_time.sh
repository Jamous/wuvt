find . -maxdepth 1 -name "*.mp3" -print0 |
while IFS= read -r -d '' f; do
    ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$f"
done |
awk '{sum += $1} END {
    h = int(sum/3600)
    m = int((sum%3600)/60)
    s = int(sum%60)
    printf "%02d:%02d:%02d\n", h, m, s
}'
