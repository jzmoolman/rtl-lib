#!/bin/sh
set -e

SIMVISION_CFG=simvision/rr_arb_tree_tb.tcl
if [[ -f "$SIMVISION_CFG" ]]; then
    EXTRA_ARGS="-input $SIMVISION_CFG"
else
    EXTRA_ARGS=""
fi

xrun \
  -sv \
  -f tb/arb/filelist_xrun.f \
  -top rr_arb_tree_tb \
  -access +rwc \
  -gui \
  $EXTRA_ARGS 
