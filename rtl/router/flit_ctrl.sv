module flit_ctrl
    import router_pkg::*;
#(
    parameter int unsigned DestWidth
) (
        input  logic                  clk_i,
        input  logic                  rst_ni,

        input  logic                 valid_i,     // this input has a flit present this cycle
        input  flit_type_e           type_i,      // that flit's type field (HEAD/BODY/TAIL/HEAD_TAIL)
        input  logic [DestWidth-1:0] rc_port_i,   // route_compute's live port_o for this input
        input  logic                 gnt_i,       // did this input win + transfer this cycle
        output logic [DestWidth-1:0] dest_o       // Value to drive into the xbar's in_dest_i[i]
    );

    typedef enum logic  {
        IDLE,
        ACTIVE
    } state_e;

    logic [DestWidth-1:0] latched_port_q, latched_port_d;
    state_e               state_q, state_d;


    assign dest_o = (state_q == IDLE) ? rc_port_i : latched_port_q;

    always_comb begin
        state_d = state_q;
        latched_port_d = latched_port_q;


        if (state_q == IDLE && valid_i && type_i == HEAD && gnt_i) begin
            latched_port_d = rc_port_i;
            state_d = ACTIVE;
        end
        if (state_q == ACTIVE && valid_i && type_i == TAIL && gnt_i) begin
            state_d = IDLE;
        end
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (~rst_ni) begin
            state_q  <= IDLE;
            latched_port_q <= '0;
        end else begin
            state_q <= state_d;
            latched_port_q <= latched_port_d;
        end
    end

endmodule
