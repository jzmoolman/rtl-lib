create_library_set -name lib_typical \
    -timing [list /apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5/lib/sky130_tt_1.8_25_nldm.lib]

create_rc_corner -name rc_typical
create_delay_corner -name delay_typical \
    -library_set lib_typical \
    -rc_corner rc_typical

create_constraint_mode -name constraints_typical \
    -sdc_files [list constraints/fifo.sdc]

create_analysis_view -name view_typical \
    -constraint_mode constraints_typical \
    -delay_corner delay_typical

set_analysis_view -setup [list view_typical] -hold [list view_typical]
