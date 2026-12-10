#!/bin/bash

# Get current date and set file
date=$(date +"%Y-%m-%d-%H_%M")
filename="/home/jbitrick/wuvt/wuvt_$date.ogg"

#Capture stream
ffmpeg -i https://stream.wuvt.vt.edu/wuvt-hq.ogg -t 04:30:00 -c copy "$filename"

