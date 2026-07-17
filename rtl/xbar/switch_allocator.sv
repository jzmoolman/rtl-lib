module switch_allocator #(
    parameter int unsigned NumIn = 2,
    parameter int unsigned NumOut = 2,
    /// Dependent parameter, do **not** overwrite.
    parameter int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1
    ) (
        input logic clk_i,
        input logic rst_ni,
        // req_i[o][i] input i request and output o
        input  logic [NumOut-1:0][NumIn-1:0]  req_i,
        // per-input grant, OR-reduced output o
        output logic [NumIn-1:0]             gnt_o,

        // per-output valid / downstream ready (AXI-style vld/rdy)
        output logic [NumOut-1:0]               out_valid_o,
        input  logic [NumOut-1:0]               out_ready_i,
        // per output wining input index, for driving a swithc-traversal mux
        output logic [NumOut-1:0][IdxWidth-1:0] idx_o
    );

    logic [NumOut-1:0][NumIn-1:0] gnt;

    generate
        for (genvar o = 0; o < NumOut; o++) begin : gen_alloc
            rr_arb_tree #(
                .NumIn     (NumIn),
                .DataWidth (1),
                .AxiVldRdy (1'b1),
                .LockIn    (1'b1)
            ) i_arb (
                .clk_i   (clk_i),
                .rst_ni  (rst_ni),
                .flush_i (1'b0),
                .rr_i    ('0),
                .req_i   (req_i[o]),
                .gnt_o   (gnt[o]),
                .data_i  ('0),              // allocator does not move payload
                .req_o   (out_valid_o[o]),
                .gnt_i   (out_ready_i[o]),
                .data_o  (),
                .idx_o   (idx_o[o])
            );
        end
    endgenerate

    always_comb begin
        gnt_o = '0;
        for (int o = 0; o < NumOut; o++) begin
            gnt_o |=gnt[o];
        end
    end


endmodule
