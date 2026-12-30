#!/bin/bash
# Mac end-to-end: 24fps mp4 -> RIFE 2x -> 48fps lightweight mp4.  usage: ./mac_interp48.sh in.mp4 out48.mp4
set -e
cd ~/nn-interp
IN="$1"; OUT="$2"; F=./ffmpeg; R=./rife-ncnn-vulkan-20221029-macos
rm -rf frames_in frames_out && mkdir frames_in frames_out
t0=$(date +%s)
$F -v error -i "$IN" frames_in/%08d.png
t1=$(date +%s); echo "extract_s $((t1-t0)) frames $(ls frames_in | wc -l)"
$R/rife-ncnn-vulkan -i frames_in -o frames_out -m $R/rife-v4.6 > rife.log 2>&1
t2=$(date +%s); echo "rife_s $((t2-t1)) frames $(ls frames_out | wc -l)"
$F -v error -y -framerate 48 -i frames_out/%08d.png -i "$IN" -map 0:v -map 1:a? -c:v libx264 -preset slow -crf 24 -maxrate 4M -bufsize 8M -profile:v high -level 4.1 -pix_fmt yuv420p -g 96 -c:a aac -b:a 128k -movflags +faststart "$OUT"
t3=$(date +%s); echo "encode_s $((t3-t2)) total_s $((t3-t0))"
rm -rf frames_in frames_out
ls -la "$OUT"
