#set TOP cva6_fifo_v3

#set LIB_FILE /apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5
#set LIB_FILES [list \
#    lef/sky130_scl_9T.lef \
#    lef/sky130_scl_9T.tlef \
#]

#set NETLIST netlist/cva6_fifo_v3_netlist.v
#set SDC contraints/fifo.sdc

#create_library_set -name lib_typical -timing [list $LIB_FILE]
#create_rc_corner -name rc_typical
#create_delay_corner -name delay_typical -library_set lib_typical -rc_corner rc_typical
#create_contraint_mode -name contraints_typical -sdc_files [list $SDC]
#create_analysis_view -name view_typical -contraint_mode contraints_typical -delay_corner delay_typical
#set_analysis_view -setup [list view_typical] -hold [list view_typical]

#read_physical -lef $LEF_FILES
#read_netlist $NETLEFT
#init_design



# new 
source scripts/config.tcl

set TOP cva6_fifo_v3

set TECH_FILE /apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/libs/sky130_fd_pr_main/techfile.tf

set LEF_FILES [list \
/apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5/lef/sky130_scl_9T.tlef \
/apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5/lef/sky130_scl_9T.lef \
]

set NETLIST netlist/cva6_fifo_v3_netlist_1.7ns.v 
set SDC constraints/fifo.sdc

set init_top_cell $TOP
set init_verilog $NETLIST
set init_lef_file $LEF_FILES
set init_mmmc_file scripts/mmmc.tcl

init_design



floorplan -site CoreSite -r 1.0 0.6 5 5 5 5

place_design

timeDesign -preCTS

report_area > reports/innovus_area.rpt
report_timing > reports/innovus_timing_preCTS.rpt
saveDesign innovus/cva6_fifo_v3_placed.enc

