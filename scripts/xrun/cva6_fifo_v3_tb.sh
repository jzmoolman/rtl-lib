
  -top cva6_fifo_v3_tb \
  -access +rwc \
  -gui



#!/bin/sh
set -e

SIMVISION_CFG=simvision/cva6_fifo_v3_tb.tcl
if [[ -f "$SIMVISION_CFG" ]]; then
    EXTRA_ARGS="-input $SIMVISION_CFG"
else
    EXTRA_ARGS=""
fi

xrun \
  -sv \
  -f tb/fifo/filelist_xrun.f \
  -top cva6_fifo_v3_tb \
  -access +rwc \
  -gui \
  $EXTRA_ARGS


