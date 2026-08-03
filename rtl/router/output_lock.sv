module output_lock
    import router_pkg::*;
#(
    parameter int unsigned NumIn,
    parameter int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,

    input  logic [NumIn-1:0]        req_i,        // raw per-input requests for this one output
    input  flit_type_e [NumIn-1:0]  type_i,       // each input's current flit type
    input  logic [IdxWidth-1:0]     idx_i,        // switch_allocator's idx_o[o], fed back
    input  logic                    xfer_i,       // out_valid_o[o] && out_ready_i[o]

    output logic [NumIn-1:0]        masked_req_o  // gated requests -> switch_allocator's req_i
);

    logic                 owner_valid_q, owner_valid_d;
    logic [IdxWidth-1:0]  owner_idx_q, owner_idx_d;


    always_comb begin
        owner_valid_d = owner_valid_q;    // Hold previous state
        owner_idx_d   = owner_idx_q;

        if (!owner_valid_q) begin
            // FREE: only a HEAD winning this cycle claims ownership
            if (xfer_i && type_i[idx_i] == HEAD) begin
                owner_valid_d = 1'b1;
                owner_idx_d   = idx_i;
            end
        end else begin
            // OWNED: only the current owner's TAIL grant releases it
            if (xfer_i && idx_i == owner_idx_q && type_i[owner_idx_q] == TAIL) begin
                owner_valid_d = 1'b0;
            end
        end
    end

    always_comb begin
        for (int i = 0; i < NumIn; i++) begin
            masked_req_o[i] = owner_valid_q
                ? (req_i[i] && (owner_idx_q == IdxWidth'(i)))
                : req_i[i];
        end
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            owner_valid_q <= '0;
            owner_idx_q <= '0;
        end else begin
            owner_valid_q <= owner_valid_d;
            owner_idx_q <= owner_idx_d;
        end
    end

endmodule

