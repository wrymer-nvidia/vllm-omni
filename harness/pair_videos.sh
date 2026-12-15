#!/bin/bash
# Per-camera side-by-side clips for the PR body: base (left), head with SAGE_ATTN (right), two-pass x264.
# usage: pair_videos.sh <base.mp4> <sage.mp4> <outdir>
names=(front_wide_120fov cross_right_120fov cross_left_120fov)
D="fontsize=22:fontcolor=white:box=1:boxcolor=black@0.6:x=10:y=10"
for c in 0 1 2; do s=$((c*201)); e=$((s+201)); n=${names[$c]}
  FC="[0:v]trim=start_frame=$s:end_frame=$e,setpts=PTS-STARTPTS,drawtext=text=base 6435c04 - $n - frame %{n}:$D[l];[1:v]trim=start_frame=$s:end_frame=$e,setpts=PTS-STARTPTS,drawtext=text=head 082e131 SAGE_ATTN - $n:$D[r];[l][r]hstack"
  ffmpeg -v error -y -i "$1" -i "$2" -filter_complex "$FC" -c:v libx264 -preset slow -b:v 10000k -maxrate 11000k -bufsize 20000k -pass 1 -passlogfile /tmp/pl$c -pix_fmt yuv420p -an -f null /dev/null
  ffmpeg -v error -y -i "$1" -i "$2" -filter_complex "$FC" -c:v libx264 -preset slow -b:v 10000k -maxrate 11000k -bufsize 20000k -pass 2 -passlogfile /tmp/pl$c -pix_fmt yuv420p -an "$3/cam${c}_${n}_base_vs_sage.mp4"
done
