create_clock -name  clk_i -period ${PERIOD} [get_ports clk_i]
set_input_delay 0.5 -clock clk_i [remove_from_collection [all_inputs] [get_ports clk_i]]
set_output_delay 0.5 -clock clk_i [all_outputs]


