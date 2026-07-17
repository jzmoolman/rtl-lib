module route_compute_tb();

    localparam int unsigned NumIn     = 4;
    localparam int unsigned NumX      = 4;
    localparam int unsigned NumY      = 4;
    localparam int unsigned MyX       = 1;
    localparam int unsigned MyY       = 2;
    localparam int unsigned XWidth    = $clog2(NumX);
    localparam int unsigned YWidth    = $clog2(NumY);
    localparam int unsigned NumOut    = 5;
    localparam int unsigned DestWidth = (NumOut > 1) ? $clog2(NumOut) : 1;

    localparam int unsigned N = 0;
    localparam int unsigned S = 1;
    localparam int unsigned E = 2;
    localparam int unsigned W = 3;
    localparam int unsigned L = 4;

`ifdef VERILATOR
    initial $display("Running under Verilator");
`else
    initial $display("Not Verilator");
`endif

    // --- DUT signals ---
    logic [NumIn-1:0][XWidth-1:0]    dest_x_i;
    logic [NumIn-1:0][YWidth-1:0]    dest_y_i;
    logic [NumIn-1:0][DestWidth-1:0] port_o;

    route_compute #(
        .NumIn (NumIn),
        .NumX  (NumX),
        .NumY  (NumY),
        .MyX   (MyX),
        .MyY   (MyY)
        ) i_dut (
            .dest_x_i (dest_x_i),
            .dest_y_i (dest_y_i),
            .port_o   (port_o)
    );

    // --- Checker ---
    task automatic check_port(string test_name, int i, logic [DestWidth-1:0] expect_port);
        assert (port_o[i] == expect_port)
            else $fatal(1, "[%s] port_o[%0d]=%0d expected %0d",
                test_name, i, port_o[i], expect_port);
    endtask

    // --- Test 1: already at destination on both axes -> Local ---
    task automatic test_local();
        $display("-- test_local --");
        for (int i = 0; i < NumIn; i++) begin
            dest_x_i[i] = XWidth'(MyX);
            dest_y_i[i] = YWidth'(MyY);
        end
        #1;
        for (int i = 0; i < NumIn; i++) begin
            check_port("local", i, DestWidth'(L));
        end
        $display("-- test_local PASS --");
    endtask

    // --- Test 2: dest_x > MyX -> East, regardless of Y (X takes priority) ---
    task automatic test_east_priority();
        $display("-- test_east_priority --");
        for (int i = 0; i < NumIn; i++) begin
            dest_x_i[i] = XWidth'(MyX + 1);
            dest_y_i[i] = YWidth'(0); // deliberately != MyY
        end
        #1;
        for (int i = 0; i < NumIn; i++) check_port("east_priority", i, DestWidth'(E));
        $display("-- test_east_priority PASS --");
    endtask

    // --- Test 3: dest_x < MyX -> West, regardless of Y (X takes priority) ---
    task automatic test_west_priority();
        $display("-- test_west_priority --");
        for (int i = 0; i < NumIn; i++) begin
            dest_x_i[i] = XWidth'(MyX - 1);
            dest_y_i[i] = YWidth'(NumY - 1); // deliberately != MyY
        end
        #1;
        for (int i = 0; i < NumIn; i++) check_port("west_priority", i, DestWidth'(W));
        $display("-- test_west_priority PASS --");
    endtask

    // --- Test 4: X local, dest_y > MyY -> North (North = +Y) ---
    task automatic test_north();
        $display("-- test_north --");
        for (int i = 0; i < NumIn; i++) begin
            dest_x_i[i] = XWidth'(MyX);
            dest_y_i[i] = YWidth'(MyY + 1);
        end
        #1;
        for (int i = 0; i < NumIn; i++) check_port("north", i, DestWidth'(N));
        $display("-- test_north PASS --");
    endtask

    // --- Test 5: X local, dest_y < MyY -> South ---
    task automatic test_south();
        $display("-- test_south --");
        for (int i = 0; i < NumIn; i++) begin
            dest_x_i[i] = XWidth'(MyX);
            dest_y_i[i] = YWidth'(MyY - 1);
        end
        #1;
        for (int i = 0; i < NumIn; i++) check_port("south", i, DestWidth'(S));
        $display("-- test_south PASS --");
    endtask

    // --- Test 6: each input lane routed independently in the same cycle ---
    task automatic test_lane_independence();
        $display("-- test_lane_independence --");

        dest_x_i[0] = XWidth'(MyX);     dest_y_i[0] = YWidth'(MyY);     // Local
        dest_x_i[1] = XWidth'(MyX + 1); dest_y_i[1] = YWidth'(MyY);     // East
        dest_x_i[2] = XWidth'(MyX - 1); dest_y_i[2] = YWidth'(MyY);     // West
        dest_x_i[3] = XWidth'(MyX);     dest_y_i[3] = YWidth'(MyY + 1); // North
        #1;

        check_port("lane_independence", 0, DestWidth'(L));
        check_port("lane_independence", 1, DestWidth'(E));
        check_port("lane_independence", 2, DestWidth'(W));
        check_port("lane_independence", 3, DestWidth'(N));
        $display("  port_o=%p", port_o);

        $display("-- test_lane_independence PASS --");
    endtask

    // --- Main ---
    initial begin
        dest_x_i = '0;
        dest_y_i = '0;

        test_local();
        test_east_priority();
        test_west_priority();
        test_north();
        test_south();
        test_lane_independence();

        $display("All tests PASSED");
        $finish;
    end

endmodule
