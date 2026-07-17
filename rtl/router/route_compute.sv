module route_compute #(
        parameter int unsigned NumIn = 4, // input ports this ruoter's xbar
        parameter int unsigned NumX = 4,  // grid size X
        parameter int unsigned NumY = 4, //  grid size y

       /// Dependent parameter, do **not** overwrite.
        parameter int unsigned XWidth = $clog2(NumX),
        parameter int unsigned YWidth = $clog2(NumY),

        parameter int unsigned NumOut = 5, // N, S, E, W, L

        parameter int unsigned MyX,
        parameter int unsigned MyY,

        /// Dependent parameter, do **not** overwrite.
        parameter int DestWidth = (NumOut > 1) ? $clog2(NumOut) : 1
    ) (
        input  logic [NumIn-1:0][XWidth-1:0] dest_x_i,
        input  logic [NumIn-1:0][YWidth-1:0] dest_y_i,
        output logic [NumIn-1:0][DestWidth-1:0] port_o
    );

    localparam int unsigned N=0;
    localparam int unsigned S=1;
    localparam int unsigned E=2;
    localparam int unsigned W=3;
    localparam int unsigned L=4;

    always_comb begin
        for (int i = 0; i < NumIn; i++)  begin
            if (dest_x_i[i] != MyX)  begin
                if (dest_x_i[i] > MyX) begin
                    port_o[i] = E;
                end else begin
                    port_o[i] = W;
                end
            end else if (dest_y_i[i] != MyY)  begin
                if (dest_y_i[i] > MyY) begin
                    port_o[i] = N;
                end else begin
                    port_o[i] = S;
                end
            end else begin
              port_o[i] = L;
            end
        end
    end

endmodule






