// Generic NxM arbitrating crossbar.
// Each output independently arbitrates among inputs targeting that output.

module xbar #(
        parameter int NumIn = 2,
        parameter int NumOut = 2,
        parameter int DataWidth = 32,
       /// Dependent parameter, do **not** overwrite.
        parameter int DestWidth = (NumOut > 1) ? $clog2(NumOut) : 1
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
    logic [NumOut-1:0][NumIn-1:0] gnt;

    generate
        for (genvar o = 0; o < NumOut; o++) begin : gen_output

            for (genvar i = 0; i < NumIn; i++) begin : gen_req
                assign req[o][i] =
                    in_valid_i[i] && (in_dest_i[i] == DestWidth'(o));
            end

            rr_arb_tree #(
                .NumIn(NumIn),
                .DataWidth(DataWidth),
                .AxiVldRdy(1'b1),
                .LockIn(1'b1)
                ) arb_i (
                    .clk_i(clk_i),
                    .rst_ni(rst_ni),
                    .flush_i(1'b0),
                    .rr_i('0),
                    .req_i(req[o]),
                    .gnt_o(gnt[o]),
                    .data_i(in_data_i),
                    .req_o(out_valid_o[o]),
                    .gnt_i(out_ready_i[o]),
                    .data_o(out_data_o[o]),
                    .idx_o()
                );
        end
    endgenerate

    always_comb begin
        in_ready_o = '0;
        for (int o = 0; o < NumOut; o++) begin
            in_ready_o |= gnt[o];
        end
    end

endmodule
