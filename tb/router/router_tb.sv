module router_tb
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
        $dumpvars(0, router_tb);
    end
`else
    initial $display("Not Verilator");
`endif

    // --- DUT ---
    localparam int unsigned NumX     = 4;
    localparam int unsigned NumY     = 4;
    localparam int unsigned NumPorts = 5;
    localparam int unsigned MyX      = 1;   // deliberately != MyY, avoids masking N/S vs E/W bugs
    localparam int unsigned MyY      = 2;   // (same convention as route_compute_tb.sv)

    // Port index encoding (fixed, matches route_compute/xbar convention)
    localparam int unsigned N = 0;
    localparam int unsigned S = 1;
    localparam int unsigned E = 2;
    localparam int unsigned W = 3;
    localparam int unsigned L = 4;

    logic [NumPorts-1:0]  in_valid_i;
    flit_t [NumPorts-1:0] in_flit_i;
    logic [NumPorts-1:0]  in_ready_o;

    logic [NumPorts-1:0]  out_valid_o;
    flit_t [NumPorts-1:0] out_flit_o;
    logic [NumPorts-1:0]  out_ready_i;

    router #(
        .NumX (NumX),
        .NumY (NumY),
        .MyX  (MyX),
        .MyY  (MyY)
    ) i_router (
        .clk_i       (clk_i),
        .rst_ni      (rst_ni),

        .in_valid_i  (in_valid_i),
        .in_flit_i   (in_flit_i),
        .in_ready_o  (in_ready_o),

        .out_valid_o (out_valid_o),
        .out_flit_o  (out_flit_o),
        .out_ready_i (out_ready_i)
    );

    // --- Clocking block ---
    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input  in_ready_o, out_valid_o, out_flit_o;
        output in_valid_i, in_flit_i, out_ready_i;
    endclocking

    // --- TEST 1: after reset, with all inputs idle (in_valid_i=0), confirm
    // nothing spontaneously asserts — in_ready_o and out_valid_o must stay 0
    // even with in_flit_i driven to garbage (all-1s). Proves the router
    // gates everything on in_valid_i rather than leaking flit content
    // through while idle.
    task automatic test_reset();
        $display("-- test_reset --");

        cb.in_flit_i <= '1;
        @(cb);
        // settle signals
        @(cb);

        for (int p = 0; p < NumPorts; p++) begin
            assert (cb.in_ready_o[p] == 1'b0)
                else $fatal(1, "[reset] cycle=%0d: in_ready_o[%0d]=%b expected 0",
                    cycle_cnt, p, cb.in_ready_o[p]);
            assert (cb.out_valid_o[p] == 1'b0)
                else $fatal(1, "[reset] cycle=%0d: out_valid_o[%0d]=%b expected 0",
                    cycle_cnt, p, cb.out_valid_o[p]);
        end

        $display("-- test_reset PASS --");
    endtask

    // --- TEST 2: basic single-flit (HEAD_TAIL) routing end-to-end. Inject a
    // flit on Local targeting (X=3, Y=2); XY routing should send it East
    // (X differs from MyX, takes priority over Y). Confirms out_valid_o/
    // in_ready_o assert on the correct ports AND that out_flit_o carries the
    // flit through switch_traversal unchanged — not just that some output
    // fired.
    task automatic test_basic();
        flit_t flit;
        $display("-- test_basic --");

        flit._type = HEAD_TAIL;
        flit.dest = {2'd3, 2'd2};  // X=3, Y=2 -> East
        flit.data = 8'hAA;          // arbiraty payload, just need to pass through unchanged

        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L] <= flit;

        @(cb);
        // No settle cycle needed here (contrast test_reset's two @(cb)s):
        // nothing this check depends on is register-gated on this exact edge.
        // flit_ctrl stays IDLE (type is HEAD_TAIL, not HEAD, so it never
        // latches); output_lock's owner_valid_q stays 0 (HEAD_TAIL never
        // acquires -- see test_head_tail_no_lock in output_lock_tb.sv); and
        // switch_allocator's out_valid_o this cycle depends on last cycle's
        // already-settled round-robin pointer, not the one updating right
        // now. See feedback_clocking_block_input_lag for the general rule.

        assert (cb.in_ready_o[L] == 1'b1 && cb.out_valid_o[E] == 1'b1)
           else $fatal(1, "[basic] cycle=%0d: in_ready_o[L]=%b expected 1 out_valid_o[E]=%b expected 1",
               cycle_cnt, cb.in_ready_o[L], cb.out_valid_o[E]);
         assert (cb.out_flit_o[E] == flit)
           else $fatal(1, "[basic] cycle=%0d: out_flit_o[e]=%0h expected %0h",
               cycle_cnt, cb.out_flit_o[E], flit);
        $display("-- test_basic PASS --");

        cb.in_valid_i[L] <= 1'b0;
        cb.in_flit_i[L]  <= '0;
        @(cb);
    endtask

    // --- TEST 3:
    // ?? full in description

    task automatic test_contention();
        logic [NumPorts-1:0] seen;
        flit_t flit_a, flit_b;
        $display("-- test_contention --");

        seen = '0;

        flit_a._type = HEAD_TAIL;
        flit_a.dest = {2'd3, 2'd2};  // X=3, Y=2 -> East
        flit_a.data = 8'hAA;          // arbiraty payload, just need to pass through unchanged

        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L] <= flit_a;

        flit_b._type = HEAD_TAIL;
        flit_b.dest = {2'd3, 2'd2};  // X=3, Y=2 -> East
        flit_b.data = 8'hFF;          // arbiraty payload, just need to pass through unchanged

        cb.in_valid_i[W] <= 1'b1;
        cb.in_flit_i[W] <= flit_b;
        @(cb);

        repeat(2) begin
            assert($onehot0({cb.in_ready_o[L], cb.in_ready_o[W]}))
                else $fatal(1, "[contention] cycle=%0d: both L and W granted simultaneoulsy", cycle_cnt);

            if (cb.in_ready_o[L]) begin
                assert (!seen[L]) else $fatal(1, "[contention] Port Local granted twice");
                cb.in_valid_i[L] <= 1'b0;
                seen[L] = 1'b1;
            end

            if (cb.in_ready_o[W]) begin
                assert (!seen[W]) else $fatal(1, "[contention] Port West granted twice");
                cb.in_valid_i[W] <= 1'b0;
                seen[W] = 1'b1;
            end

            @(cb);

        end

        assert (seen == 5'b11000)
           else $fatal(1, "[contention] expected contenders not served: seen=%b", seen);

        $display("-- test_contention PASS --");

        cb.in_valid_i[L] <= 1'b0;
        cb.in_flit_i[L]  <= '0;
        cb.in_valid_i[W] <= 1'b0;
        cb.in_flit_i[W]  <= '0;
        @(cb);
    endtask

    // --- TEST 4: combines multi-flit continuity with contention. L sends a
    // HEAD/BODY/TAIL packet to East; W tries to send to the same output
    // partway through. W's request must stay masked the whole time L owns
    // the lock, proving output_lock actually blocks a real contender (not
    // just that a solo multi-flit packet happens to stay together).
    task automatic test_wormhole_lock();
        flit_t flit_a, flit_b;
        $display("-- test_wormhole_lock --");

        flit_a._type = HEAD;
        flit_a.dest = {2'd3, 2'd2};  // X=3, Y=2 -> East
        flit_a.data = 8'hAA;

        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L] <= flit_a;
        @(cb);

        // HEAD wins and acquires the lock on this edge. Safe to check here
        // with no settle cycle: masked_req_o uses owner_valid_q's CURRENT
        // (pre-acquire) value for this cycle's own arbitration, not the one
        // just written -- same reasoning as test_basic's no-settle case.
        assert (cb.in_ready_o[L] == 1'b1)
            else $fatal(1, "[wormhole_lock] cycle=%0d: HEAD: Port Local not granted", cycle_cnt);
        assert (cb.out_flit_o[E].data == 8'hAA)
            else $fatal(1, "[wormhole_lock] cycle=%0d: HEAD: out_flit_o[E].data=%0h expected %0h",
                cycle_cnt, cb.out_flit_o[E].data, 8'hAA);

        flit_a._type = BODY;
        flit_a.dest = {2'd3, 2'd2};  // ignored by flit_ctrl once ACTIVE (uses the latched port instead)
        flit_a.data = 8'hBB;

        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L] <= flit_a;

        flit_b._type = HEAD_TAIL;    // self-contained: never acquires the lock itself
        flit_b.dest = {2'd3, 2'd2};  // same dest as flit_a -> East, so W actually contends with L
        flit_b.data = 8'hFF;

        cb.in_valid_i[W] <= 1'b1;
        cb.in_flit_i[W] <= flit_b;
        @(cb);

        // BODY continues through on this edge (owner_valid_q stable at 1 --
        // it already flipped on the HEAD edge above, not transitioning here).
        assert (cb.in_ready_o[L] == 1'b1)
            else $fatal(1, "[wormhole_lock] cycle=%0d: BODY: Port Local not granted", cycle_cnt);
        assert (cb.out_flit_o[E].data == 8'hBB)
            else $fatal(1, "[wormhole_lock] cycle=%0d: BODY: out_flit_o[E].data=%0h expected %0h",
                cycle_cnt, cb.out_flit_o[E].data, 8'hBB);
        assert (cb.in_ready_o[W] == 1'b0)
            else $fatal(1, "[wormhole_lock] cycle=%0d: BODY: Port West must stay masked", cycle_cnt);

        flit_a._type = TAIL;
        flit_a.dest = {2'd3, 2'd2};  // ignored by flit_ctrl once ACTIVE (uses the latched port instead)
        flit_a.data = 8'hCC;

        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L] <= flit_a;
        @(cb);

        // TAIL transfers on this same edge; the release (owner_valid_q 1->0)
        // it triggers only takes effect NEXT cycle, so W is still correctly
        // masked here -- one more @(cb) below before W can actually win.
        assert (cb.in_ready_o[L] == 1'b1)
            else $fatal(1, "[wormhole_lock] cycle=%0d: TAIL: Port Local not granted", cycle_cnt);
        assert (cb.out_flit_o[E].data == 8'hCC)
            else $fatal(1, "[wormhole_lock] cycle=%0d: TAIL: out_flit_o[E].data=%0h expected %0h",
                cycle_cnt, cb.out_flit_o[E].data, 8'hCC);
        assert (cb.in_ready_o[W] == 1'b0)
            else $fatal(1, "[wormhole_lock] cycle=%0d: TAIL: Port West must stay masked", cycle_cnt);

        // L's packet is done; W is still pending, waiting for the release.
        cb.in_valid_i[L] <= 1'b0;
        cb.in_flit_i[L]  <= '0;
        @(cb);

        // Settle cycle: the release triggered by the TAIL edge above has now
        // landed, so W's previously-masked HEAD should finally win.
        assert (cb.in_ready_o[W] == 1'b1)
            else $fatal(1, "[wormhole_lock] cycle=%0d: Port West was never released", cycle_cnt);
        assert (cb.out_flit_o[E].data == 8'hFF)
            else $fatal(1, "[wormhole_lock] cycle=%0d: out_flit_o[E].data=%0h expected %0h",
                cycle_cnt, cb.out_flit_o[E].data, 8'hFF);

        $display("-- test_wormhole_lock PASS --");

        cb.in_valid_i[W] <= 1'b0;
        cb.in_flit_i[W]  <= '0;
        @(cb);
    endtask

    // --- TEST 5: backpressure. With out_ready_i[E] held low, a HEAD_TAIL
    // flit targeting East should show up on out_valid_o/out_flit_o (the
    // router has something ready to send) but must NOT transfer -- in_ready_o[L]
    // stays 0 and the data stays locked in across multiple stalled cycles,
    // matching xbar_tb.sv's already-proven test_backpressure_lockin at the
    // crossbar level. Once out_ready_i[E] finally goes high, the transfer
    // completes on that same edge. Deliberately kept simple (single flit,
    // no lock/contention interaction) -- see the "too many moving parts"
    // note for why that combination is being deferred.
    task automatic test_backpressure();
        flit_t flit;
        logic [NumPorts-1:0] out_ready;
        $display("-- test_backpressure --");

        flit._type = HEAD_TAIL;
        flit.dest  = {2'd3, 2'd2};  // X=3, Y=2 -> East
        flit.data  = 8'hDD;

        // Whole-vector write, not a bit-select: out_ready_i has never been
        // driven through the clocking block before (only ever blocking-
        // assigned once in initial), and an indexed cb write as the FIRST
        // touch of a signal silently fails to take effect under Verilator.
        // See feedback_cb_output_first_write_must_be_whole_vector.
        out_ready       = '1;
        out_ready[E]    = 1'b0;
        cb.out_ready_i  <= out_ready;
        cb.in_valid_i[L] <= 1'b1;
        cb.in_flit_i[L]  <= flit;
        @(cb);

        // out_valid_o/out_flit_o are combinational off the request itself
        // (rr_arb_tree's AxiVldRdy req_o), independent of out_ready_i -- no
        // settle needed. in_ready_o (gnt_o) only pulses once ready is also
        // high, so it must stay 0 here.
        repeat (3) begin
            assert (cb.out_valid_o[E] == 1'b1)
                else $fatal(1, "[backpressure] cycle=%0d: out_valid_o[E]=%b expected 1",
                    cycle_cnt, cb.out_valid_o[E]);
            assert (cb.in_ready_o[L] == 1'b0)
                else $fatal(1, "[backpressure] cycle=%0d: Port Local granted while stalled", cycle_cnt);
            assert (cb.out_flit_o[E].data == 8'hDD)
                else $fatal(1, "[backpressure] cycle=%0d: out_flit_o[E].data=%0h expected %0h",
                    cycle_cnt, cb.out_flit_o[E].data, 8'hDD);
            @(cb);
        end

        cb.out_ready_i <= '1;
        @(cb);

        // Ready finally high -- transfer completes on this same edge.
        assert (cb.in_ready_o[L] == 1'b1)
            else $fatal(1, "[backpressure] cycle=%0d: Port Local not granted once ready", cycle_cnt);
        assert (cb.out_flit_o[E].data == 8'hDD)
            else $fatal(1, "[backpressure] cycle=%0d: out_flit_o[E].data=%0h expected %0h",
                cycle_cnt, cb.out_flit_o[E].data, 8'hDD);

        $display("-- test_backpressure PASS --");

        cb.in_valid_i[L] <= 1'b0;
        cb.in_flit_i[L]  <= '0;
        @(cb);
    endtask


    // --- Main ---
    initial begin
        rst_ni = 1'b0;

        in_valid_i  = '0;
        in_flit_i   = '0;
        out_ready_i = '1;

        repeat (3) @(cb);
        rst_ni = 1'b1;
        @(cb);

        test_reset();
        test_basic();
        test_contention();
        test_wormhole_lock();
        test_backpressure();

        @(cb);

        $display("All tests PASSED at cycle %0d", cycle_cnt);
        $finish();
    end

endmodule
