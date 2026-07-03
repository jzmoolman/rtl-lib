module rr_arb_tree_tb ();

    localparam int CLOCK_PERIOD = 10;
    localparam int NumIn        = 4;
    localparam int DataWidth    = 8;

    logic clk_i;
    logic rst_ni;
    logic [31:0] cycle_cnt;

    initial clk_i     = 1'b0;
    initial cycle_cnt = '0;

    always #(CLOCK_PERIOD / 2) clk_i = ~clk_i;

    always begin : sys_monitor
        @(posedge clk_i);
        cycle_cnt = cycle_cnt + 1;
    end

    initial begin
        #2000;
        $display("TIMEOUT at cycle %0d", cycle_cnt);
        $finish;
    end

    `ifdef VERILATOR
    initial begin
        $dumpfile("waves.vcd");
        $dumpvars(0, rr_arb_tree_tb);
    end
    `endif

    `ifdef VERILATOR
    initial $display("Running under Verilator");
    `else
    initial $display("Not Verilator");
    `endif

    //  --- DUT signals ---
    logic                            flush_i;
    logic [$clog2(NumIn)-1:0]        rr_i;
    logic [NumIn-1:0]                req_i;
    logic [NumIn-1:0]                gnt_o;
    logic [NumIn-1:0][DataWidth-1:0] data_i;
    logic                            req_o;
    logic [DataWidth-1:0]            data_o;
    logic                            gnt_i;
    logic [$clog2(NumIn)-1:0]        idx_o;

    rr_arb_tree #(
        .NumIn(NumIn),
        .DataWidth(DataWidth),
        .AxiVldRdy(1'b1)
        ) dut (
        .clk_i   (clk_i),
        .rst_ni  (rst_ni),
        .flush_i (flush_i),
        .rr_i    (rr_i),
        .req_i   (req_i),
        .gnt_o   (gnt_o),
        .data_i  (data_i),
        .req_o   (req_o),
        .gnt_i   (gnt_i),
        .data_o  (data_o),
        .idx_o   (idx_o)
    );

    // ---- Clocking block ----
    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input  gnt_o, req_o, data_o, idx_o;
        output flush_i, rr_i, req_i, data_i, gnt_i;
    endclocking


    // ---- Structural checker ----
    // Call after @(cb) when grant is expected; read sample cb inputs.
    task automatic check_grant(string test_name);
        logic[NumIn-1:0] expected_gnt;
        assert ($onehot0(cb.gnt_o))
           else $fatal(1, "[%s] cycle=%0d: gnt_o not one-hot: %b",
                 test_name, cycle_cnt, cb.gnt_o);

        if (|cb.gnt_o) begin
            expected_gnt = NumIn'(1'b1) << cb.idx_o;
            assert (cb.gnt_o == expected_gnt)
                 else $fatal(1, "[%s] cycle=%0d: idx_o=%0d does not match gnt_o=%b",
                 test_name, cycle_cnt, cb.idx_o,  cb.gnt_o);

            assert (cb.data_o == data_i[cb.idx_o])
                 else $fatal(1, "[%s] cycle=%0d: data_o=0x%0h data_i[%0d]=0x%0h mismatch",
                 test_name, cycle_cnt, cb.data_o, cb.idx_o, data_i[cb.idx_o]);
        end
    endtask


    task automatic test_single();
        $display("-- test_single_req --");

        cb.gnt_i <= 1'b1;
        cb.req_i <= 4'b0001;
        cb.data_i <= {8'd4, 8'd3, 8'd2, 8'd1};
        @(cb);

        while (~cb.gnt_o[0]) @(cb);
        check_grant("single_req");
        $display("  cycle=%0d: req[0] granted, idx_o=%0d data_o=0x%0h",
                 cycle_cnt, cb.idx_o,  cb.data_o);

        cb.req_i <= '0;
        cb.gnt_i <= 1'b0;
        @(cb);

        $display("-- test_single_req PASS --");
    endtask

    // ---- Test 2: all 4 requesters contend simultaneously ----
    // Verifies: one grant per cycle, each requester served exactly once
    // before the priority rotates back.
    task automatic test_contention();
        logic [NumIn-1:0] seen;

        $display("-- test_contention --");
        seen = '0;

        cb.gnt_i  <= 1'b1;
        cb.req_i  <= 4'b1111;
        cb.data_i <= {8'd4, 8'd3, 8'd2, 8'd1};
        @(cb);

        repeat (NumIn) begin
            check_grant("contention");
            assert (~seen[cb.idx_o])
                else $fatal(1, "[contention] req[%0d] granted twice before full rotation",
                    cb.idx_o);
            seen[cb.idx_o] = 1'b1;
            $display("  cycle=%0d: req[%0d] granted, data_o=0x%0h gnt_o=%b",
                cycle_cnt, cb.idx_o, cb.data_o, cb.gnt_o);
            @(cb);
        end

        assert (&seen)
          else $fatal(1, "[contention] not all request served: seen=%b", seen);

        cb.req_i <= '0;
        cb.gnt_i <= 1'b0;
        @(cb);

        $display("-- test_contention PASS --");
    endtask

    // ---- Test 3: back-pressure ----
    // gnt_i held low for several cycles; verifies gnt_o stays deasserted,
    // then releases gnt_i and verifies the grant fires.
    task automatic test_backpressure();
        $display("-- test_backpressure --");

        cb.gnt_i  <= 1'b0;
        cb.req_i  <= 4'b0010;
        cb.data_i <= {8'd4, 8'd3, 8'd2, 8'd1};
        @(cb);

         repeat (3) begin
            assert (cb.gnt_o === '0)
                else $fatal(1, "[backpressure] cycle=%0d: gnt_o=%b fired while gnt_i=0",
                            cycle_cnt, cb.gnt_o);
            $display("  cycle=%0d: back-pressure held, req_o=%b gnt_o=%b",
                     cycle_cnt, cb.req_o, cb.gnt_o);
            @(cb);
        end

        cb.gnt_i <= 1'b1;
        @(cb);

        while (~cb.gnt_o[1]) @(cb);
        check_grant("backpressure");
        $display("  cycle=%0d: req[1] granted after back-pressure release", cycle_cnt);

        cb.req_i <= '0;
        cb.gnt_i <= 1'b0;
        @(cb);

        $display("-- test_backpressure PASS --");
    endtask

    // --- Main ---
    initial begin
        rst_ni  = 1'b0;
        flush_i = 1'b0;
        rr_i    = '0;
        req_i   = '0;
        data_i  = '0;
        gnt_i   = 1'b0;

        repeat (3) @(cb);
        rst_ni = 1'b1;
        @(cb);

        test_single();
        test_contention();
        test_backpressure();

        $display("All tests PASSED at cycle %0d", cycle_cnt);
        $finish;
    end

    endmodule

