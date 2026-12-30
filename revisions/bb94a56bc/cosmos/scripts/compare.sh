#!/bin/bash
set -eu
mode=$1
for metric in psnr ssim; do
  ffmpeg -nostdin -hide_banner -nostats -threads 4 -i "runs/${mode}-base/measured_0.mp4" -threads 4 -i "runs/${mode}-head/measured_0.mp4" -filter_complex_threads 4 -lavfi "$metric=stats_file=${mode}-$metric.txt" -f null -
  test "$(wc -l < "${mode}-$metric.txt")" -eq 1407
done
