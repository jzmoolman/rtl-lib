module xbar_tb();

    localparam int unsigned CLOCK_PERIOD = 10;

    localparam int unsigned NumIn        = 4;
    localparam int unsigned NumOut       = 2;
    localparam int unsigned DataWidth    = 8;
    localparam int unsigned DestWidth    = (NumOut > 1) ? $clog2(NumOut) : 1;

    logic clk_i;
    logic rst_ni;
    logic [31:0] cycle_cnt;

    initial clk_i     = 1'b0;
    initial cycle_cnt = 1'b0;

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
    initial $display("Running under Verilator");
`else
   initial $display("Not Verilator");
`endif

`ifdef VERILATOR
    initial  begin
      $dumpfile("waves.vcd");
      $dumpvars(0, xbar_tb);
    end
`endif

    // --- DUT signals ---
    logic [NumIn-1:0]                in_ready_o;
    logic [NumIn-1:0]                in_valid_i;
    logic [NumIn-1:0][DataWidth-1:0] in_data_i;
    logic [NumIn-1:0][DestWidth-1:0] in_dest_i;

    logic [NumOut-1:0]                out_ready_i;
    logic [NumOut-1:0]                out_valid_o;
    logic [NumOut-1:0][DataWidth-1:0] out_data_o;

    xbar #(
        .NumIn(NumIn),
        .NumOut(NumOut),
        .DataWidth(DataWidth)
        ) i_dut (
        .clk_i       (clk_i),
        .rst_ni      (rst_ni),
        .in_ready_o  (in_ready_o),
        .in_valid_i  (in_valid_i),
        .in_data_i   (in_data_i),
        .in_dest_i   (in_dest_i),
        .out_ready_i (out_ready_i),
        .out_valid_o (out_valid_o),
        .out_data_o  (out_data_o)
    );
    // --- Clocking block ---
    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input in_ready_o, out_valid_o, out_data_o;
        output in_valid_i, in_data_i, in_dest_i, out_ready_i;
    endclocking

    // --- Checker ---
    task automatic check_route(string test_name, int o, logic [DataWidth-1:0] expect_data);
        assert (cb.out_data_o[o] ==  expect_data)
            else $fatal(1, "[%s] cycle=%0d: out_data_o[%0d]=0x%0h expected 0x%0h",
                test_name, cycle_cnt, o, cb.out_data_o[o], expect_data);
    endtask

    // --- Test 1: single input to single output ---
    task automatic test_single_route();
        $display("-- test_single_route  --");

        cb.out_ready_i <= '1;
        cb.in_valid_i[0] <= 1'b1;
        cb.in_data_i[0] <= 8'hAA;
        cb.in_dest_i[0] <= DestWidth'(0);
        @(cb);

        while (~cb.in_ready_o[0]) @(cb);
        assert(cb.out_valid_o[0])
            else $fatal(1, "[single_route] cycle=%0d: out_valid_o[0] not asserted on grant",
                cycle_cnt);
        check_route("single_route", 0, 8'hAA);
        $display("  cycle=%0d: in[0] -> out[0] data=0x%0h", cycle_cnt, cb.out_data_o[0]);

        cb.in_valid_i[0] <= 1'b0;
        @(cb);

        $display("-- test_single_route PASS --");
    endtask

    // ---- Test 2: disjoint outputs arbitrate independently and in parallel ----
    task automatic test_parallel_disjoint();
        $display("-- test_parallel_disjoint --");

        cb.out_ready_i   <= '1;
        cb.in_valid_i[0] <= 1'b1;
        cb.in_data_i[0]  <= 8'h11;
        cb.in_dest_i[0]  <= DestWidth'(0);
        cb.in_valid_i[1] <= 1'b1;
        cb.in_data_i[1]  <= 8'h22;
        cb.in_dest_i[1]  <= DestWidth'(1);
        @(cb);

        assert (cb.in_ready_o[0] && cb.in_ready_o[1])
            else $fatal(1, "[parallel_disjoint] cycle=%0d: expected both in_ready_o[0:1] high, got %b",
                cycle_cnt, cb.in_ready_o);

        check_route("parallel_disjoint", 0, 8'h11);
        check_route("parallel_disjoint", 1, 8'h22);
        $display("  cycle=%0d: in[0]->out[0]=0x%0h in[1]->out[1]=0x%0h",
                 cycle_cnt, cb.out_data_o[0], cb.out_data_o[1]);

        cb.in_valid_i[0] <= 1'b0;
        cb.in_valid_i[1] <= 1'b0;
        @(cb);

        $display("-- test_parallel_disjoint PASS --");
    endtask

    // ---- Test 3: multiple inputs contending for the same output ----
    task automatic test_contention();
        logic [2:0] seen;
        $display("--test contention --");
        seen = '0;

        cb.out_ready_i   <= '1;
        cb.in_valid_i[0] <= 1'b1;
        cb.in_data_i[0]  <= 8'h01;
        cb.in_dest_i[0]  <= DestWidth'(0);
        cb.in_valid_i[1] <= 1'b1;
        cb.in_data_i[1]  <= 8'h02;
        cb.in_dest_i[1]  <= DestWidth'(0);
        cb.in_valid_i[2] <= 1'b1;
        cb.in_data_i[2]  <= 8'h03;
        cb.in_dest_i[2]  <= DestWidth'(0);
        @(cb);

        repeat(3) begin
            assert ($onehot0(cb.in_ready_o[2:0]))
                else $fatal(1, "[contention] cycle=%0d: more than one grant among contenders: %b",
                    cycle_cnt, cb.in_ready_o[2:0]);
            if (cb.in_ready_o[0]) begin
                assert (~seen[0]) else $fatal(1, "[Contetion] in[0] grated twice");
                seen[0] = 1'b1;
                cb.in_valid_i[0] <= 1'b0;
            end
            if (cb.in_ready_o[1]) begin
                assert (~seen[1]) else $fatal(1, "[Contetion] in[1] grated twice");
                seen[1] = 1'b1;
                cb.in_valid_i[1] <= 1'b0;
            end
            if (cb.in_ready_o[2]) begin
                assert (~seen[2]) else $fatal(1, "[Contetion] in[2] grated twice");
                seen[2] = 1'b1;
                cb.in_valid_i[2] <= 1'b0;
            end
            $display("  cycle=%0d: in_ready_o=%b out_data_o[0]=0x%0h",
                     cycle_cnt, cb.in_ready_o, cb.out_data_o[0]);
            @(cb);
        end

        assert (seen == 3'b111)
            else $fatal(1, "[contention] not all contenders served: seen=%b", seen);

        $display("-- test_contention PASS --");
    endtask

    // ---- Test 4: back-pressure holds data stable; new arrivals can't jump the queue ----
    task automatic test_backpressure_lockin();
        logic [DataWidth-1:0] locked_data;
        $display("-- test_backpressure_lockin --");

        cb.out_ready_i   <= '0;
        cb.in_valid_i[1] <= 1'b1;
        cb.in_data_i[1]  <= 8'h55;
        cb.in_dest_i[1]  <= DestWidth'(0);
        @(cb);

        assert (cb.out_valid_o[0])
            else $fatal(1, "[backpressure_lockin] cycle=%0d: out_valid_o[0] should assert regardless of ready",
                        cycle_cnt);
        assert (~cb.in_ready_o[1])
            else $fatal(1, "[backpressure_lockin] cycle=%0d: in_ready_o[1] should stay low while out_ready_i[0]=0",
                        cycle_cnt);
        locked_data = cb.out_data_o[0];
        $display("  cycle=%0d: stalled, out_data_o[0]=0x%0h locked in", cycle_cnt, locked_data);

        // A competing request for the same output arrives while stalled.
        cb.in_valid_i[2] <= 1'b1;
        cb.in_data_i[2]  <= 8'h99;
        cb.in_dest_i[2]  <= DestWidth'(0);

        repeat (3) begin
            @(cb);
            assert (cb.out_data_o[0] == locked_data)
                else $fatal(1, "[backpressure_lockin] cycle=%0d: out_data_o[0] changed under backpressure: 0x%0h -> 0x%0h",
                            cycle_cnt, locked_data, cb.out_data_o[0]);
            $display("  cycle=%0d: still stalled, out_data_o[0]=0x%0h holds", cycle_cnt, cb.out_data_o[0]);
        end

        cb.out_ready_i <= '1;
        @(cb);

        while (~cb.in_ready_o[1]) @(cb);
        assert (cb.out_data_o[0] == locked_data)
            else $fatal(1, "[backpressure_lockin] cycle=%0d: winner changed at release: 0x%0h -> 0x%0h",
                        cycle_cnt, locked_data, cb.out_data_o[0]);
        $display("  cycle=%0d: released, in[1] granted with data=0x%0h", cycle_cnt, cb.out_data_o[0]);

        cb.in_valid_i[1] <= 1'b0;
        @(cb);

        // The late-arriving request from in[2] should now win its own turn.
        while (~cb.in_ready_o[2]) @(cb);
        assert (cb.out_data_o[0] == 8'h99)
            else $fatal(1, "[backpressure_lockin] cycle=%0d: in[2] not routed correctly after in[1]: 0x%0h",
                        cycle_cnt, cb.out_data_o[0]);
        $display("  cycle=%0d: in[2] granted after in[1], data=0x%0h", cycle_cnt, cb.out_data_o[0]);

        cb.in_valid_i[2] <= 1'b0;
        @(cb);

        $display("-- test_backpressure_lockin PASS --");
    endtask


    // --- Main ---
    initial begin
        rst_ni      = 1'b0;
        in_valid_i  = '0;
        in_data_i   = '0;
        in_dest_i   = '0;
        out_ready_i = '0;

        repeat (3) @(cb);
        rst_ni = 1'b1;
        @(cb);

        test_single_route();
        test_parallel_disjoint();
        test_contention();
        test_backpressure_lockin();

        $display("All tests PASSED at cycle %0d", cycle_cnt);
        $finish;


    end


endmodule
