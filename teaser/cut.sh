#!/bin/bash
# Cuts and mixes the film into WORK/teaser.mp4, then measures it. "cut.sh sound" makes only the sound again.
set -e
. "$(dirname "$0")/settings.sh"
OUT=$WORK/teaser.mp4
[ -n "$EDL" ] || { EDL=$WORK/edl.json; python3 "$HERE/edit/edl.py" "$EDL"; }
python3 "$HERE/edit/cut.py" "$EDL" "$OUT" $1
echo "-- loudness"; ffmpeg -hide_banner -i "$OUT" -af ebur128=peak=true -vn -f null - 2>&1 | tail -14
echo "-- voices over the rest"; python3 "$HERE/edit/levels.py"
echo "-- silences"; ffmpeg -hide_banner -i "$OUT" -af silencedetect=n=-45dB:d=0.7 -vn -f null - 2>&1 | grep silence_ || echo none
# A picture every 2 s, and the frames on both sides of every cut.
LOOK=$WORK/look; rm -rf "$LOOK"; mkdir -p "$LOOK/cuts"
ffmpeg -v error -i "$OUT" -vf "fps=1/2,scale=384:-1,tile=5x9" -q:v 4 "$LOOK/film%d.jpg"
i=0; for t in $(cat "$WORK/cut/cuts.txt"); do i=$((i + 1))
  ffmpeg -v error -ss "$(python3 -c "print($t-1/60-.003)")" -i "$OUT" -frames:v 1 -vf "scale=384:-1,tile=2x1" "$LOOK/cuts/$(printf %02d $i).jpg" </dev/null &
done; wait
ls -la "$OUT"
