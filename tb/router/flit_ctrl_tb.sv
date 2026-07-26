module flit_ctrl_tb
    import router_pkg::*;
();

    localparam int unsigned CLOCK_PERIOD = 10;

    logic clk_i;
    logic rst_ni;
    logic [31:0] cycle_cnt;


    initial clk_i     = 1'b0;
    initial cycle_cnt = '0;

    always #(CLOCK_PERIOD / 2) clk_i = ~clk_i;

    always begin : sys_monitor
        @(posedge clk_i)
        cycle_cnt = cycle_cnt + 1;
    end

    initial begin
        #2000
        $display("Simulation TIMEOUT");
        $finish();
    end

`ifdef VERILATOR
    initial begin
        $display("Running under Verilator");
        $dumpfile("waves.vcd");
        $dumpvars(0, flit_ctrl_tb);
    end
`else
    initial $display("Not Verilator");
`endif

    // --- DUT ---
    localparam int unsigned DestWidth = 4;

    logic                 valid_i;
    flit_type_e           type_i;
    logic [DestWidth-1:0] rc_port_i;
    logic                 gnt_i;
    logic [DestWidth-1:0] dest_o;

    flit_ctrl #(
      .DestWidth(DestWidth)
    ) i_flit_ctrl (
        .clk_i(clk_i),
        .rst_ni(rst_ni),

        .valid_i(valid_i),      // this input has a flit present this cycle
        .type_i(type_i),        // that flit's type field (HEAD/BODY/TAIL/HEAD_TAIL)
        .rc_port_i(rc_port_i),  // route_compute's live port_o for this input
        .gnt_i(gnt_i),          // did this input win + transfer this cycle
        .dest_o(dest_o)         // Value to drive into the xbar's in_dest_i[i]
    );

    // --- Clocking block ---

    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input dest_o;
        output valid_i, type_i, rc_port_i, gnt_i;
    endclocking

    // --- TEST 1: after reset, confirm state_q == IDLE (observable indirectly via dest_o == rc_port_i).
    task automatic test_reset();
        $display("-- test_reset --");

        cb.valid_i   <= '0;
        cb.type_i    <= HEAD;
        cb.rc_port_i <= 4'b0001;
        cb.gnt_i     <= '0;
        @(cb);

        assert (cb.dest_o == 4'b0001)
            else $fatal(1, "[reset] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, 4'b0001);

        @(cb);
        $display("-- test_reset PASS --");
    endtask

    // --- TEST 2: drive a HEAD with gnt_i=0; confirm it stays IDLE next cycle and dest_o keeps
    // tracking rc_port_i live while waiting (covers the "still waiting on grant" row).
    task automatic test_head_wait_for_grant();
        logic [DestWidth-1:0] port_a;

        $display("-- test_head_wait_for_grant --");


        cb.valid_i   <= '1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= '0;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[head_wait_for_grant] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        @(cb);

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0010;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= '0;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[head_wait_for_grant] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.valid_i   <= '0;
        @(cb);
        $display("-- test_head_wait_for_grant PASS --");
    endtask

    // --- Test 3: drive a HEAD with gnt_i=1; check dest_o == rc_port_i this cycle, then next
    // cycle confirm dest_o holds that same value even though rc_port_i itself changes — this is
    // the continuity property from our clock-to-Q discussion, worth testing explicitly since 
    // it's the subtlest part of the desig
    task automatic test_head_latch_and_continuity();
        logic [DestWidth-1:0] port_a, port_b;

        $display("-- test_head_latch_and_continuity --");

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[head_latch_and_continuity] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);


        cb.type_i    <= BODY;
        port_b        = 4'b0010;
        cb.rc_port_i <= port_b;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[head_latch_and_continuity] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.type_i <= TAIL;
        @(cb);

        cb.valid_i  <= '0;
        cb.gnt_i    <= '0;
        @(cb);
        $display("-- test_head_latch_and_continuity PASS --");
    endtask


    // --- Test 4: HEAD_TAIL + gnt_i=1; confirm it stays IDLE afterward (never touches ACTIVE)
    // and behaves like test 3 for that one cycle.
    task automatic test_head_tail_single_flit();
        logic [DestWidth-1:0] port_a, port_b;

        $display("-- test_head_tail_single_flit --");

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD_TAIL;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[head_tail_single_flit] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);


        cb.type_i    <= HEAD;
        port_b        = 4'b0010;
        cb.rc_port_i <= port_b;
        cb.gnt_i     <= 1'b0;
        @(cb);

        assert (cb.dest_o == port_b)
            else $fatal(1, "[head_tail_single_flit] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_b);



        cb.valid_i  <= '0;
        cb.gnt_i    <= '0;
        @(cb);
        $display("-- test_head_tail_single_flit PASS --");

    endtask

    // Test 5: test_body_ignores_rc — once ACTIVE, drive rc_port_i to a different garbage value
    // on BODY cycles; confirm dest_o doesn't change — proves BODY genuinely reads the latch,
    // not RC.
    task automatic test_body_ignores_rc();
        logic [DestWidth-1:0] port_a, port_x;

        $display("-- test_body_ignores_rc --");

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[body_ignores_rc] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.type_i    <= BODY;
        for (int unsigned i = 0; i < 4; i++) begin
            port_x        = 4'(port_a + 1 + i);
            cb.rc_port_i <= port_x;
            @(cb);

            assert (cb.dest_o == port_a)
                else $fatal(1, "[body_ignores_rc] cycle=%0d: port_o=0x%0h expected 0x%0h",
                    cycle_cnt, cb.dest_o, port_a);
        end

        cb.type_i <= TAIL;
        @(cb);

        cb.valid_i  <= '0;
        cb.gnt_i    <= '0;
        @(cb);
        $display("-- test_body_ignores_rc PASS --");

    endtask


    // --- Test 6: once ACTIVE, deassert valid_i for a cycle or two (no flit present); confirm
    // state and latch hold unchanged, then resumes correctly — this is the wormhole-blocking case.

    task automatic test_bubble_mid_packet();
        logic [DestWidth-1:0] port_a;

        $display("-- test_bubble_mid_packet --");

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[bubble_mid_packet] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.valid_i   <= 1'b0;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[bubble_mid_packet] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[bubble_mid_packet] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.type_i <= BODY;
        cb.valid_i   <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
           else $fatal(1, "[bubble_mid_packet] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);

        cb.type_i <= TAIL;
        @(cb);

        cb.valid_i  <= '0;
        cb.gnt_i    <= '0;
        @(cb);
        $display("-- test_bubble_mid_packet PASS --");
    endtask
    // --- Test 7: from ACTIVE, TAIL + gnt_i=1; confirm next cycle is back
    // to IDLE (dest_o tracking rc_port_i again).
    task automatic test_tail_releases();
        logic [DestWidth-1:0] port_a, port_b;

        $display("-- test_tail_releases --");

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        assert (cb.dest_o == port_a)
            else $fatal(1, "[tail_releases] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_a);


        cb.type_i    <= TAIL;
        @(cb);

        cb.type_i    <= HEAD;
        port_b        = 4'b0011;
        cb.rc_port_i <= port_b;
        cb.gnt_i     <= 1'b0;
        @(cb);

        assert (cb.dest_o == port_b)
            else $fatal(1, "[tail_releases] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_b);


        cb.valid_i  <= '0;
        cb.gnt_i    <= '0;
        @(cb);
        $display("-- test_tail_releases PASS --");

    endtask

    // --- Test 8: specifically exercises the fix we just added: HEAD type + gnt_i=1 but
    // valid_i=0; confirm state stays IDLE (doesn't spuriously latch garbage). This is the one
    // regression test that justifies the explicit valid_i check existing at all.

    task automatic test_valid_gates_transition();
        logic [DestWidth-1:0] port_a, port_b;

        $display("-- test_valid_gates_transition --");

        cb.valid_i   <= 1'b0;
        cb.type_i    <= HEAD;
        port_a        = 4'b0001;
        cb.rc_port_i <= port_a;
        cb.gnt_i     <= 1'b1;
        @(cb);

        cb.valid_i   <= 1'b1;
        cb.type_i    <= HEAD;
        port_b        = 4'b0010;
        cb.rc_port_i <= port_b;
        cb.gnt_i     <= 1'b0;
        @(cb);

        assert (cb.dest_o == port_b)
            else $fatal(1, "[test_valid_gates_transition] cycle=%0d: port_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.dest_o, port_b);

        cb.valid_i <= '0;
        cb.gnt_i   <= '0;
        @(cb);

        $display("-- test_valid_gates_transition PASS --");

    endtask

    // --- Main ---
    initial begin
        rst_ni    = 1'b0;

        valid_i   = '0;
        type_i    = HEAD;
        rc_port_i = '0;
        gnt_i     = '0;

        repeat (3) @(cb);
        rst_ni    = 1'b1;
        @(cb);

        test_reset();
        test_head_wait_for_grant();
        test_head_latch_and_continuity();
        test_head_tail_single_flit();
        test_body_ignores_rc();
        test_bubble_mid_packet();
        test_tail_releases();
        test_valid_gates_transition();
        $display("All tests PASSED at cycle %0d", cycle_cnt);
        $finish();
    end
endmodule

//8. test_valid_gates_transition — specifically exercises the fix we just added: HEAD type + gnt_i=1 but valid_i=0; confirm state stays IDLE (doesn't spuriously latch garbage). This is the one regression test that justifies the explicit valid_i check existing at all.0
