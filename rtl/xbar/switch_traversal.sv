// Switch traversal (ST): per-output datapath mux, selecting each output's
// granted input via switch_allocator's idx_o. Pure datapath -- no
// arbitration logic lives here.

module switch_traversal #(
        parameter int NumIn = 2,
        parameter int NumOut = 2,
        parameter int DataWidth = 32,
       /// Dependent parameter, do **not** overwrite.
        parameter int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1
    ) (
        input  logic [NumIn-1:0][DataWidth-1:0]  in_data_i,
        input  logic [NumOut-1:0][IdxWidth-1:0]  idx_i,       // switch_allocator's idx_o
        output logic [NumOut-1:0][DataWidth-1:0] out_data_o
    );

    always_comb begin
        for (int o = 0; o < NumOut; o++) begin
            out_data_o[o] = in_data_i[idx_i[o]];
        end
    end

endmodule
