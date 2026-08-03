module output_lock_tb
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
        $dumpvars(0, output_lock_tb);
    end
`else
    initial $display("Not Verilator");
`endif

    // --- DUT ---
    localparam int unsigned NumIn    = 4;
    localparam int unsigned IdxWidth = (NumIn > 1) ? $clog2(NumIn) : 1;

    logic [NumIn-1:0]       req_i;
    flit_type_e [NumIn-1:0] type_i;
    logic [IdxWidth-1:0]    idx_i;
    logic                   xfer_i;
    logic [NumIn-1:0]       masked_req_o;

    output_lock #(
        .NumIn (NumIn)
    ) i_output_lock (
        .clk_i        (clk_i),
        .rst_ni       (rst_ni),

        .req_i        (req_i),        // raw per-input requests for this one output
        .type_i       (type_i),       // each input's current flit type
        .idx_i        (idx_i),        // switch_allocator's idx_o[o], fed back
        .xfer_i       (xfer_i),       // out_valid_o[o] && out_ready_i[o]
        .masked_req_o (masked_req_o)  // gated requests, feeds switch_allocator's req_i[o]
    );

    // --- Clocking block ---

    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input  masked_req_o;
        output req_i, type_i, idx_i, xfer_i;
    endclocking

    // --- TEST 1: after reset, confirm FREE — no owner yet, so masked_req_o is a pure
    // passthrough of req_i (nothing has won ownership, so nothing should be masked).
    task automatic test_reset();
        $display("-- test_reset --");

        cb.req_i  <= 4'b1011;
        cb.xfer_i <= 1'b0;
        @(cb);

        assert (cb.masked_req_o == 4'b1011)
            else $fatal(1, "[reset] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, 4'b1011);

        @(cb);
        $display("-- test_reset PASS --");
    endtask

    // --- TEST 2: Hold/mask — once genuinely OWNED (past the acquire edge and
    // settled), a competing input's request stays masked across several
    // BODY cycles even though req_i keeps showing it as requesting. This
    // checks steady-state OWNED behavior, distinct from test_acquire (which
    // only checks the single cycle right after acquiring) — the previous
    // version of this test checked cb.masked_req_o on the very same edge
    // that owner_valid_q transitioned on, so it was accidentally reading the
    // pre-acquire passthrough value and passing for the wrong reason (see
    // feedback_clocking_block_input_lag).
    task automatic test_hold_mask();
        logic [NumIn-1:0]    req_pattern;
        logic [IdxWidth-1:0] owner_idx;
        $display("-- test_hold_mask --");

        req_pattern = 4'b1011;      // inputs 0, 1, 3 all requesting
        owner_idx   = 2'd0;         // input 0 wins arbitration
        cb.req_i  <= req_pattern;
        cb.type_i <= '{default: HEAD};
        cb.idx_i  <= owner_idx;
        cb.xfer_i <= 1'b1;         // HEAD transfers this cycle -> acquire
        @(cb);

        cb.xfer_i <= 1'b0;
        @(cb); // settle: now genuinely OWNED, masked_req_o reflects it

        // Hold across several BODY cycles with no further xfer — inputs 1
        // and 3 stay masked out the whole time despite req_i still showing them.
        repeat (3) begin
            assert (cb.masked_req_o == (req_pattern & (4'b0001 << owner_idx)))
                else $fatal(1, "[hold_mask] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                    cycle_cnt, cb.masked_req_o, (req_pattern & (4'b0001 << owner_idx)));
            @(cb);
        end

        // clean release via the owner's TAIL, so the DUT is FREE again afterward
        cb.type_i[owner_idx] <= TAIL;
        cb.xfer_i            <= 1'b1;
        @(cb);

        cb.xfer_i <= 1'b0;
        @(cb);

        $display("-- test_hold_mask PASS --");
    endtask

    // --- TEST 3: two inputs contend for this output; input 0 wins the HEAD
    // grant this cycle. Ownership latches on this edge, so masked_req_o
    // still reads as plain passthrough for THIS cycle — the mask only shows
    // up one cycle later, once owner_valid_q has settled (see
    // feedback_clocking_block_input_lag: masked_req_o depends on a register
    // transitioning on the acquire edge itself).
    task automatic test_acquire();
        logic [NumIn-1:0]    req_pattern;
        logic [IdxWidth-1:0] owner_idx;
        $display("-- test_acquire --");

        req_pattern = 4'b0101;      // inputs 0 and 2 both requesting
        owner_idx   = 2'd0;         // input 0 wins arbitration
        cb.req_i  <= req_pattern;
        cb.type_i <= '{default: HEAD};
        cb.idx_i  <= owner_idx;
        cb.xfer_i <= 1'b1;         // HEAD transfers this cycle -> acquire
        @(cb);

        cb.xfer_i <= 1'b0;
        @(cb);

        assert (cb.masked_req_o == (req_pattern & 4'b0001))
            else $fatal(1, "[acquire] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, (req_pattern & 4'b0001));

        // release output lock
        cb.type_i[owner_idx] <= TAIL;
        cb.xfer_i <= 1'b1;
        @(cb);

        $display("-- test_acquire PASS --");
    endtask

    // --- TEST 4: acquire ownership, then release it via the owner's TAIL
    // grant, and confirm masked_req_o goes back to a plain passthrough of
    // req_i — proving the lock actually lets go, not just that the release
    // drive didn't crash anything. Same two-edge-plus-settle structure as
    // test_acquire (acquire edge, release edge, then one settle cycle before
    // checking masked_req_o — see feedback_clocking_block_input_lag).
    task automatic test_release();
        logic [NumIn-1:0]    req_pattern;
        logic [IdxWidth-1:0] owner_idx;
        $display("-- test_release --");

        req_pattern = 4'b0101;      // inputs 0 and 2 both requesting
        owner_idx   = 2'd2;         // input 2 wins arbitration
        cb.req_i  <= req_pattern;
        cb.type_i <= '{default: HEAD};
        cb.idx_i  <= owner_idx;
        cb.xfer_i <= 1'b1;         // HEAD transfers this cycle -> acquire
        @(cb);

        cb.type_i[owner_idx] <= TAIL;
        cb.xfer_i <= 1'b1;
        @(cb);

        cb.xfer_i <= 1'b0;
        // wait for masked_req_o to settle
        @(cb);

        assert (cb.masked_req_o == req_pattern)
            else $fatal(1, "[release] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, req_pattern);

        @(cb);

        $display("-- test_release PASS --");
    endtask

    // --- TEST 5: while OWNED, a transfer reported against a DIFFERENT index
    // (idx_i != owner_idx_q), even carrying TAIL, must NOT release or move
    // the lock — only the current owner's own idx_i+TAIL combination may do
    // that. This can't happen for real once masked_req_o feeds back into
    // switch_allocator (a non-owner's request is already gated out), but
    // output_lock's own release condition explicitly checks
    // idx_i == owner_idx_q — this is the regression test that proves that
    // guard actually matters, same spirit as flit_ctrl_tb's
    // test_valid_gates_transition.
    task automatic test_non_owner_transfer();
        logic [NumIn-1:0]    req_pattern;
        logic [IdxWidth-1:0] owner_idx, other_idx;
        $display("-- test_non_owner_transfer --");

        req_pattern = 4'b0101;      // inputs 0 and 2 both requesting
        owner_idx   = 2'd0;         // input 0 wins arbitration
        other_idx   = 2'd2;         // input 2: not the owner
        cb.req_i  <= req_pattern;
        cb.type_i <= '{default: HEAD};
        cb.idx_i  <= owner_idx;
        cb.xfer_i <= 1'b1;         // HEAD transfers this cycle -> acquire
        @(cb);

        // spurious "transfer" reported for the non-owner index, with TAIL type —
        // must not release the lock.
        cb.idx_i             <= other_idx;
        cb.type_i[other_idx] <= TAIL;
        cb.xfer_i            <= 1'b1;
        @(cb);

        cb.xfer_i <= 1'b0;
        @(cb); // settle

        assert (cb.masked_req_o == (req_pattern & (4'b0001 << owner_idx)))
            else $fatal(1, "[non_owner_transfer] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, (req_pattern & (4'b0001 << owner_idx)));

        // clean release via the real owner's TAIL, so the DUT is FREE again afterward
        cb.idx_i             <= owner_idx;
        cb.type_i[owner_idx] <= TAIL;
        cb.xfer_i            <= 1'b1;
        @(cb);

        cb.xfer_i <= 1'b0;
        @(cb);

        $display("-- test_non_owner_transfer PASS --");
    endtask

    // --- TEST 6: a HEAD_TAIL flit (single-flit packet) transferring on a
    // FREE output must NOT leave the lock OWNED afterward. The acquire
    // condition only matches type_i[idx_i]==HEAD, so a HEAD_TAIL transfer
    // never acquires in the first place — intentional, since a single-flit
    // packet completes in the same cycle it starts, so there's nothing left
    // to protect once it's gone. That reasoning was never actually checked
    // before this test. Confirm masked_req_o stays a full passthrough (not
    // masked to just the transferring input) both right after the transfer
    // edge and one settle cycle later, proving no delayed/latent acquire
    // either.
    task automatic test_head_tail_no_lock();
        logic [NumIn-1:0]       req_pattern;
        flit_type_e [NumIn-1:0] type_pattern;
        logic [IdxWidth-1:0]    winner_idx;
        $display("-- test_head_tail_no_lock --");

        req_pattern           = 4'b0101;      // inputs 0 and 2 both requesting
        winner_idx            = 2'd0;         // input 0 wins arbitration, single-flit packet
        type_pattern          = '{default: HEAD};
        type_pattern[winner_idx] = HEAD_TAIL;

        cb.req_i  <= req_pattern;
        cb.type_i <= type_pattern;
        cb.idx_i  <= winner_idx;
        cb.xfer_i <= 1'b1;         // HEAD_TAIL transfers this cycle
        @(cb);

        assert (cb.masked_req_o == req_pattern)
            else $fatal(1, "[head_tail_no_lock] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, req_pattern);

        cb.xfer_i <= 1'b0;
        @(cb); // settle

        assert (cb.masked_req_o == req_pattern)
            else $fatal(1, "[head_tail_no_lock] cycle=%0d: masked_req_o=0x%0h expected 0x%0h",
                cycle_cnt, cb.masked_req_o, req_pattern);

        $display("-- test_head_tail_no_lock PASS --");
    endtask

    // --- Main ---
    initial begin
        rst_ni  = 1'b0;

        req_i   = '0;
        type_i  = '{default: HEAD};
        idx_i   = '0;
        xfer_i  = 1'b0;

        repeat (3) @(cb);
        rst_ni  = 1'b1;
        @(cb);

        test_reset();
        test_hold_mask();
        test_acquire();
        test_release();
        test_non_owner_transfer();
        test_head_tail_no_lock();

        $display("All tests PASSED at cycle %0d", cycle_cnt);
        $finish();
    end

endmodule
