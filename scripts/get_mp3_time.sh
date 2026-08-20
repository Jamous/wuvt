find . -maxdepth 1 -name "*.mp3" -print0 |
while IFS= read -r -d '' f; do
    duration=$(ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$f")

    awk -v d="$duration" -v name="$(basename "$f")" '
    BEGIN {
        total = int(d)
        m = int(total / 60)
        s = total % 60
        printf "%-50s %5d:%02d\n", name, m, s
    }'

    echo "$duration"
done |
awk '
/\.mp3 / {
    print
    next
}
{
    sum += $1
}
END {
    h = int(sum / 3600)
    m = int((sum % 3600) / 60)
    s = int(sum % 60)
    printf "%s\n", "-----------------------------------------------------------"
    printf "%-50s %02d:%02d:%02d\n", "Total:", h, m, s
}'
