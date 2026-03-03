# Chnage a songs metadata
`
ffmpeg -i intro_1.mp3 -map 0 -codec copy -metadata artist="Jazzy J" -metadata title="Introduction" -metadata album="Jazzy J" output.mp3
`

# Check a songs metadata
`
ffprobe -v quiet -show_entries format_tags -of default=noprint_wrappers=1 intro_1.mp3
`
