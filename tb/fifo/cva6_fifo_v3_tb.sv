module cva6_fifo_v3_tb ();
    logic clk_i;
    logic rst_ni;
    logic [31:0] cycle_ctr;

    localparam int CLOCKPERIOD = 10;
    localparam int DATA_WIDTH = 32;
    localparam int DEPTH = 8;
    localparam type dtype = logic [DATA_WIDTH-1:0];
    localparam int ADDR_DEPTH = (DEPTH > 1) ? $clog2(DEPTH) : 1;

    initial clk_i = 1'b0;
    always #(CLOCKPERIOD / 2) clk_i = ~clk_i;

    initial cycle_ctr = '0;
    always begin : sys_monitor
        @(posedge clk_i);
        cycle_ctr = cycle_ctr + 1;
    end

    always @(posedge clk_i) begin
        #1
        $display("cycle=%0d rst=%0b push=%0b pop=%0b full=%0b empty=%0b usage=%0d data_i=0x%0h data_o=0x%0h",
                 cycle_ctr, rst_ni, push_i, pop_i, full_o, empty_o, usage_o, data_i, data_o);
    end

    logic                  flush_i;
    logic                  full_o;
    logic                  empty_o;
    logic [ADDR_DEPTH-1:0] usage_o;
    dtype                  data_i;
    logic                  push_i;
    dtype                  data_o;
    logic                  pop_i;


    dtype rdata;

    cva6_fifo_v3 #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .FALL_THROUGH(1'b1)
    ) fifo_i (
        .clk_i  (clk_i),
        .rst_ni (rst_ni),
        .testmode_i(1'b0),
        .flush_i(flush_i),
        .full_o (full_o),
        .empty_o(empty_o),
        .usage_o(usage_o),
        .data_i (data_i),
        .push_i (push_i),
        .data_o (data_o),
        .pop_i  (pop_i)
    );




    // ---- Clocking block ----
    clocking cb @(posedge clk_i);
        default input #1step output #1;
        input  full_o, empty_o, data_o, usage_o;
        output flush_i, push_i, data_i, pop_i;
    endclocking

    task automatic push(input dtype data);
        while (cb.full_o) @(cb);

        cb.push_i <= 1'b1;
        cb.pop_i  <= 1'b0;
        cb.data_i <= data;

        @(cb);

        cb.push_i <= 1'b0;
        cb.data_i <= '0;
    endtask

    task automatic pop(output dtype data);
        while (cb.empty_o) @(cb);

        // data_o is valid now because FIFO is not empty
        data = cb.data_o;

        // now consume the current word
        cb.pop_i  <= 1'b1;
        cb.push_i <= 1'b0;

        @(cb);

        cb.pop_i <= 1'b0;
    endtask

    initial begin
        // Reset
        rst_ni = 1'b0;
        flush_i = 1'b0;
        push_i  = 1'b0;
        pop_i   = 1'b0;
        data_i  = '0;

        repeat (3) @(posedge clk_i);
        rst_ni = '1;

        // Synchronize with the clocking block
        @(cb);
        push(32'h0a);
        pop(rdata);

        $display("Popped: 0x%0h", rdata);

       if (rdata !== 32'h0a) begin
           $fatal(1, "Expected 0x0a, got 0x%0h", rdata);
       end


        $display("Simulation completed");
        $finish;
    end


    initial begin
        #1000;
        $display("TIMEOUT at cycle %0d", cycle_ctr);
        $finish;
    end

    `ifdef VERILATOR
    initial begin
        $dumpfile("waves.vcd");
        $dumpvars(0, cva6_fifo_v3_tb);
    end
    `endif

    `ifdef VERILATOR
    initial $display("Running under Verilator");
    `else
    initial $display("Not Verilator");
    `endif

endmodule

