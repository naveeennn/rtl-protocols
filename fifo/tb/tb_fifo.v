`timescale 1ns/1ps

module tb_fifo;

reg clk;
reg reset;
reg [7:0] data_in;
reg wr;
reg rd;

wire [7:0] data_out;
wire full;
wire empty;

integer i;
integer expected;
integer errors = 0;
reg [7:0] exp_wr_rd [0:5];   // expected read order during simultaneous WR + RD

// DUT
fifo dut(
    .clk(clk),
    .reset(reset),
    .data_in(data_in),
    .wr(wr),
    .rd(rd),
    .data_out(data_out),
    .full(full),
    .empty(empty)
);

//--------------------------------------------------
// Clock
//--------------------------------------------------

initial clk = 0;
always #5 clk = ~clk;

//--------------------------------------------------
// Test
//--------------------------------------------------

initial begin

    $dumpfile("fifo.vcd");
    $dumpvars(0,tb_fifo);

    reset   = 1;
    wr      = 0;
    rd      = 0;
    data_in = 0;

    repeat(2) @(posedge clk);
    reset = 0;

    //--------------------------------------------------
    // TEST 1 : WRITE
    //--------------------------------------------------

    $display("\n========== TEST 1 : WRITE ==========");

    for(i=0;i<8;i=i+1)
    begin
        @(negedge clk);
        wr      = 1;
        rd      = 0;
        data_in = i;

        @(posedge clk);

        $display("WRITE=%0d  FULL=%b EMPTY=%b",
                 data_in,full,empty);
    end

    // Try overflow

    @(negedge clk);
    data_in = 8'hAA;
    wr = 1;

    @(posedge clk);

    if(full)
        $display("PASS : FIFO FULL");
    else begin
        errors = errors + 1;
        $display("FAIL : FIFO should be FULL");
    end

    @(negedge clk);
    wr = 0;

    //--------------------------------------------------
    // TEST 2 : READ
    //--------------------------------------------------

    $display("\n========== TEST 2 : READ ==========");

    expected = 0;

    for(i=0;i<8;i=i+1)
    begin

        @(negedge clk);
        rd = 1;
        wr = 0;

        @(posedge clk);

        if(data_out == expected)
            $display("PASS : Expected=%0d Received=%0d",
                     expected,data_out);
        else begin
            errors = errors + 1;
            $display("FAIL : Expected=%0d Received=%0d",
                     expected,data_out);
        end

        expected = expected + 1;

    end

    @(negedge clk);
    rd = 0;

    @(posedge clk);

    if(empty)
        $display("PASS : FIFO EMPTY");
    else begin
        errors = errors + 1;
        $display("FAIL : FIFO should be EMPTY");
    end

    //--------------------------------------------------
    // TEST 3 : SIMULTANEOUS WR/RD
    //--------------------------------------------------

    $display("\n========== TEST 3 : WR + RD ==========");

    // preload FIFO

    for(i=0;i<4;i=i+1)
    begin
        @(negedge clk);
        wr = 1;
        rd = 0;
        data_in = 8'hA0+i;

        @(posedge clk);
    end

    for(i=0;i<6;i=i+1)
    begin
        @(negedge clk);

        wr = 1;
        rd = 1;
        data_in = 8'hB0+i;

        @(posedge clk);

        // 4 preloaded bytes come out first, then the bytes written here
        exp_wr_rd[0] = 8'hA0; exp_wr_rd[1] = 8'hA1; exp_wr_rd[2] = 8'hA2;
        exp_wr_rd[3] = 8'hA3; exp_wr_rd[4] = 8'hB0; exp_wr_rd[5] = 8'hB1;
        if (data_out === exp_wr_rd[i] && !full && !empty)
            $display("PASS : DIN=%h  DOUT=%h (expected %h)  FULL=%b EMPTY=%b",
                     data_in,data_out,exp_wr_rd[i],full,empty);
        else begin
            errors = errors + 1;
            $display("FAIL : DIN=%h  DOUT=%h (expected %h)  FULL=%b EMPTY=%b",
                     data_in,data_out,exp_wr_rd[i],full,empty);
        end

    end

    @(negedge clk);
    wr = 0;
    rd = 0;

    //--------------------------------------------------
    // TEST 4 : RESET
    //--------------------------------------------------

    $display("\n========== TEST 4 : RESET ==========");

    @(negedge clk);
    reset = 1;

    @(posedge clk);

    if(empty && !full)
        $display("PASS : RESET OK");
    else begin
        errors = errors + 1;
        $display("FAIL : RESET FAILED");
    end

    $display("FULL=%b EMPTY=%b DATA_OUT=%h",
             full,empty,data_out);

    @(negedge clk);
    reset = 0;

    //--------------------------------------------------
    // TEST 5 : OVERFLOW
    //--------------------------------------------------

    $display("\n========== TEST 5 : OVERFLOW ==========");

    for(i=0;i<9;i=i+1)
    begin
        @(negedge clk);
        wr = 1;
        rd = 0;
        data_in = i;

        @(posedge clk);
    end

    if(full)
        $display("PASS : OVERFLOW BLOCKED");
    else begin
        errors = errors + 1;
        $display("FAIL : FULL FLAG ERROR");
    end

    @(negedge clk);
    wr = 0;

    //--------------------------------------------------
    // TEST 6 : UNDERFLOW
    //--------------------------------------------------

    $display("\n========== TEST 6 : UNDERFLOW ==========");

    for(i=0;i<9;i=i+1)
    begin
        @(negedge clk);
        rd = 1;
        wr = 0;

        @(posedge clk);
    end

    if(empty)
        $display("PASS : UNDERFLOW HANDLED");
    else begin
        errors = errors + 1;
        $display("FAIL : EMPTY FLAG ERROR");
    end

    @(negedge clk);
    rd = 0;

    //--------------------------------------------------

    if (errors == 0)
        $display("\n*** FIFO: ALL TESTS PASSED ***");
    else
        $display("\n*** FIFO: %0d TEST(S) FAILED ***", errors);

    $finish;

end

endmodule