########################################################################
# Setup
########################################################################

set_db hdl_search_path {rtl/fifo}

#set_db lib_search_path {/apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_sc1_9T_0.0.5/lib}
set_db library [list \
/apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5/lib/sky130_tt_1.8_25_nldm.lib]

########################################################################
# Read RTL
########################################################################

read_hdl -sv cva6_fifo_v3.sv

########################################################################
# Elaborate
########################################################################

elaborate cva6_fifo_v3
check_design

########################################################################
# Synthesis
########################################################################

set PERIOD 1.7
read_sdc constraints/fifo.sdc

syn_generic
syn_map
syn_opt

########################################################################
# Reports
########################################################################

report_area   > reports/cva6_fifo_v3_area_${PERIOD}ns.rpt
report_timing > reports/cva6_fifo_v3_timing_${PERIOD}ns.rpt
report_power  > reports/cva6_fifo_v3_power_${PERIOD}ns.rpt

########################################################################
# Netlist
########################################################################

write_hdl > netlist/cva6_fifo_v3_netlist_${PERIOD}ns.v
