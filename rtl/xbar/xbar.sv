// Generic NxM arbitrating crossbar.
// Each output independently arbitrates among inputs targeting that output.

module xbar #(
        parameter int NumIn = 2,
        parameter int NumOut = 2,
        parameter int DataWidth = 32,
       /// Dependent parameter, do **not** overwrite.
        parameter int DestWidth = (NumOut > 1) ? $clog2(NumOut) : 1,
        parameter int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1
    ) (

        input logic clk_i,
        input logic rst_ni,

        // Input ports
        output logic [NumIn-1:0]                in_ready_o,
        input  logic [NumIn-1:0]                in_valid_i,
        input  logic [NumIn-1:0][DataWidth-1:0] in_data_i,
        input  logic [NumIn-1:0][DestWidth-1:0] in_dest_i,

        // Output ports
        input  logic [NumOut-1:0]                out_ready_i,
        output logic [NumOut-1:0]                out_valid_o,
        output logic [NumOut-1:0][DataWidth-1:0] out_data_o
    );

    logic [NumOut-1:0][NumIn-1:0] req;
    logic [NumOut-1:0][IdxWidth-1:0] gnt_idx;


    always_comb begin
        for (int o = 0; o < NumOut; o++) begin
            for (int i = 0; i < NumIn; i++) begin
                req[o][i] = in_valid_i[i] && (in_dest_i[i] == DestWidth'(o));
            end
        end
    end

    switch_allocator #(
        .NumIn(NumIn),
        .NumOut(NumOut)
        ) i_switch_allocator (
            .clk_i  (clk_i),
            .rst_ni (rst_ni),
            .req_i  (req),
            .gnt_o  (in_ready_o),
            .out_valid_o (out_valid_o),
            .out_ready_i (out_ready_i),
            .idx_o  (gnt_idx)
    );

    switch_traversal #(
        .NumIn     (NumIn),
        .NumOut    (NumOut),
        .DataWidth (DataWidth)
        ) i_switch_traversal (
            .in_data_i  (in_data_i),
            .idx_i      (gnt_idx),
            .out_data_o (out_data_o)
    );

endmodule
