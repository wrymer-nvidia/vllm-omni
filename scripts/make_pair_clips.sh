#!/bin/bash
# Side-by-side clips, base left and head right: first 89 frames of each camera.
# usage: make_pair_clips.sh <base measured_0.mp4> <head measured_0.mp4> <out dir>
cams=(front_wide cross_right cross_left)
for i in 0 1 2; do
  s=$((i*201)); e=$((s+89))
  out=$3/layerwise_35steps_${cams[$i]}_base_vs_head_89f.mp4
  ffmpeg -v error -y -i "$1" -i "$2" -filter_complex \
    "[0:v]trim=start_frame=$s:end_frame=$e,setpts=N/(30*TB)[a];[1:v]trim=start_frame=$s:end_frame=$e,setpts=N/(30*TB)[b];[a][b]hstack[o]" \
    -map "[o]" -r 30 -an -c:v libx264 -preset slow -crf 17 -pix_fmt yuv420p -movflags +faststart "$out"
done
cd "$3" && sha256sum *.mp4 > SHA256SUMS
