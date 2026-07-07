#!/bin/zsh

set -e

FILE_LIST=${1:?Usage: $0 <filelist.f> <top_module>}
TOP=${2:?Usage: $0 <filelist.f> <top_module>}

verilator \
    --lint-only \
    --Wall \
    --Wno-fatal \
    --top-module "$TOP" \
    -F "$FILE_LIST"
