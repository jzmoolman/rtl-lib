module router
    import router_pkg::*;
#(
    parameter int unsigned NumX = 4,
    parameter int unsigned NumY = 4,
    parameter int unsigned NumPorts = 5, // N, S, E, W, Local
    parameter int unsigned MyX,          // No default - see rtl/router/README.md
    parameter int unsigned MyY,          // no sane default

    // --  get correct desct
    // do not override
   parameter int unsigned XWidth = (NumX > 1) ? $clog2(NumX) : 1,
   parameter int unsigned YWidth = (NumY > 1) ? $clog2(NumY) : 1,
   parameter int unsigned DestWidth = (NumPorts > 1) ? $clog2(NumPorts) : 1,
   parameter int unsigned IdxWidth = (NumPorts > 1) ? $clog2(NumPorts) : 1
) (
    input logic clk_i,
    input logic rst_ni,

    input logic [NumPorts-1:0]   in_valid_i,
    input flit_t [NumPorts-1:0]  in_flit_i,
    output logic [NumPorts-1:0]  in_ready_o,

    output logic [NumPorts-1:0]  out_valid_o,
    output flit_t [NumPorts-1:0] out_flit_o,
    input logic [NumPorts-1:0]   out_ready_i
);
    logic [NumPorts-1:0][XWidth-1:0]    dest_x;
    logic [NumPorts-1:0][DestWidth-1:0] port;
    logic [NumPorts-1:0][YWidth-1:0]    dest_y;

    generate
    for(genvar i = 0; i < NumPorts; i++) begin: gen_dest_extract
            assign dest_x[i] = in_flit_i[i].dest[YWidth +: XWidth];
            assign dest_y[i] = in_flit_i[i].dest[YWidth-1:0];
    end
    endgenerate

    route_compute #(
        .NumIn(NumPorts),
        .NumX(NumX),
        .NumY(NumY),
        .NumOut(NumPorts),
        .MyX(MyX),
        .MyY(MyY)
    ) i_route_compute(
        .dest_x_i(dest_x),
        .dest_y_i(dest_y),
        .port_o(port)
    );

    logic [NumPorts-1:0]                gnt;   // driven by switch_allocator below
    logic [NumPorts-1:0][DestWidth-1:0] dest;

    for(genvar i = 0; i < NumPorts; i++) begin: gen_flit_ctrl
        flit_ctrl #(
            .DestWidth(DestWidth)
        ) i_flit_ctrl (
            .clk_i(clk_i),
            .rst_ni(rst_ni),

            .valid_i(in_valid_i[i]),
            .type_i(in_flit_i[i]._type),
            .rc_port_i(port[i]),
            .gnt_i(gnt[i]),
            .dest_o(dest[i])
        );
    end

    logic [NumPorts-1:0][NumPorts-1:0] req;
    logic [NumPorts-1:0][IdxWidth-1:0] idx;

    always_comb begin
        for (int o = 0; o < NumPorts; o++) begin
            for (int i = 0; i < NumPorts; i++) begin
                req[o][i] = in_valid_i[i] && (dest[i] == DestWidth'(o));
            end
        end
    end

    flit_type_e [NumPorts-1:0]          in_type;
    logic       [NumPorts-1:0][NumPorts-1:0] masked_req;

    always_comb begin
        for (int i = 0; i < NumPorts; i++) begin
            in_type[i] = in_flit_i[i]._type;
        end
    end

    generate
    for (genvar o = 0; o < NumPorts; o++) begin : gen_output_lock
        output_lock #(
            .NumIn(NumPorts)
        ) i_output_lock (
            .clk_i(clk_i),
            .rst_ni(rst_ni),
            .req_i(req[o]),
            .type_i(in_type),
            .idx_i(idx[o]),
            .xfer_i(out_valid_o[o] && out_ready_i[o]),
            .masked_req_o(masked_req[o])
        );
    end
    endgenerate

    switch_allocator #(
        .NumIn(NumPorts),
        .NumOut(NumPorts)
    ) i_switch_allocator (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .req_i(masked_req),
        .gnt_o(gnt),
        .out_valid_o(out_valid_o),
        .out_ready_i(out_ready_i),
        .idx_o(idx)
    );

    assign in_ready_o = gnt;

    switch_traversal #(
        .NumIn(NumPorts),
        .NumOut(NumPorts),
        .DataWidth($bits(flit_t))
    ) i_switch_traversal (
        .in_data_i(in_flit_i),
        .idx_i(idx),
        .out_data_o(out_flit_o)
    );

endmodule
