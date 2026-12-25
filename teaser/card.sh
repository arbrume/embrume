#!/bin/bash
# Puts a new end card on a finished film, without the takes: card.sh OLD.mp4 NEW.mp4 START_FRAME (edl.py prints the frame).
set -e
. "$(dirname "$0")/settings.sh"
OLD=$1 NEW=$2 S=$(python3 -c "print($3/60)")
count() { ffprobe -v error -count_packets -select_streams v -show_entries stream=nb_read_packets -of csv=p=0 "$1" | tr -d ,; }
bash "$HERE/graphics.sh" reveal
# The film is kept as it is up to the last key frame before the card; only the rest is coded again.
K=$(ffprobe -v error -select_streams v -skip_frame nokey -show_entries frame=pts_time -of csv=p=0 "$OLD" | tr -d , | awk -v s=$S '$1<=s+0.0001{k=$1}END{print k}')
ALL=$(count "$OLD"); N=$(python3 -c "print(round($K*60))"); mkdir -p "$WORK/card"; cd "$WORK/card"
ffmpeg -v error -y -i "$OLD" -an -c:v copy -frames:v $N head.mp4
ffmpeg -v error -y -ss "$(python3 -c "print(max(0,$K-.004))")" -i "$OLD" -i "$OVERLAYS/reveal.mov" -filter_complex \
  "[0:v]setpts=PTS-STARTPTS[a];[1:v]setpts=PTS-STARTPTS+($S-$K)/TB[r];[a][r]overlay=eof_action=repeat:enable='gte(t,$S-$K-.001)',format=yuv420p[v]" \
  -map "[v]" -frames:v $((ALL - N)) -an -c:v libx264 -preset medium -crf 18 -r 60 -color_primaries bt709 -color_trc bt709 -colorspace bt709 -video_track_timescale 15360 tail.mp4
printf "file 'head.mp4'\nfile 'tail.mp4'\n" > list.txt
ffmpeg -v error -y -f concat -safe 0 -i list.txt -i "$OLD" -map 0:v -map 1:a -c copy -movflags +faststart "$NEW"
ffmpeg -v error -i "$NEW" -f null - && [ "$(count "$NEW")" = "$ALL" ] && echo "good: $ALL frames, the first $N untouched"
