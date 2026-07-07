########################################################################
# Prameters ? set via environment:
#   DESIGN   = top-level module  (e.g. cva6_fifo_v3)
#   RTL_PATH = block RTL dir     (e.g. rtl/fifo)
#   PERIOD   = clock period ns   (default 1.7)
#   SDC_FILE = constraints file  (default constraints/<DESIGN>.sdc)
########################################################################
set DESIGN   $::env(DESIGN)
set RTL_PATH $::env(RTL_PATH)
set PERIOD   [expr {[info exists ::env(PERIOD)]   ? $::env(PERIOD)   : 1.7}]
set SDC_FILE [expr {[info exists ::env(SDC_FILE)] ? $::env(SDC_FILE) : "constraints/default.sdc"}]


########################################################################
# Library
########################################################################

set_db library [list \
/apps/share64/rhel7/cadence/cadence-20230404/sky130/sky130_release_0.0.4/sky130_scl_9T_0.0.5/lib/sky130_tt_1.8_25_nldm.lib]

########################################################################
# Read RTL ? parse filelist, handle +incdir+ and relative paths
########################################################################

set inc_dirs [list $RTL_PATH]
set rtl_files [list]
set fp [open "${RTL_PATH}/filelist.f"]
while {[gets $fp line] >= 0} {
    set line [string trim $line]
    if {$line eq "" || [string match "#*" $line]} { continue }
    if {[string match "+incdir+*" $line]} {
        set dir [string range $line 8 end]
        lappend inc_dirs "${RTL_PATH}/${dir}"
    } else {
        lappend rtl_files "${RTL_PATH}/${line}"
    }
}
close $fp

set_db hdl_search_path $inc_dirs
read_hdl -sv {*}$rtl_files

########################################################################
# Elaborate
########################################################################

elaborate $DESIGN



check_design

########################################################################
# Synthesis
########################################################################

read_sdc $SDC_FILE

syn_generic
syn_map
syn_opt

########################################################################
# Reports
########################################################################

report_area   > reports/${DESIGN}_area_${PERIOD}ns.rpt
report_timing > reports/${DESIGN}_timing_${PERIOD}ns.rpt
report_power  > reports/${DESIGN}_power_${PERIOD}ns.rpt

########################################################################
# Netlist
########################################################################

write_hdl > netlist/${DESIGN}_netlist_${PERIOD}ns.v
