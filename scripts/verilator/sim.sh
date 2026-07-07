#!/bin/zsh

set -e

FILE_LIST=${1:?Usage: $0 <filelist.f> <top_module>}
TOP=${2:?Usage: $0 <filelist.f> <top_module>}

echo "==> Building ${TOP}"

verilator \
    --binary \
    --trace \
    --Wall \
    --Wno-fatal \
    --top-module "$TOP" \
    -F "$FILE_LIST"

echo "==> Running simulation"

./obj_dir/V"${TOP}"

echo "==> Waveform written to waves.vcd"

echo "==> Done"

