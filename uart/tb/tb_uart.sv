`timescale 1ns / 1ps
//--------------------------------------------------------------------
// Self-checking UART testbench (50 MHz clock, 115200 baud, 8N1)
//  1. TX bit timing : every bit of a 0x55 frame lasts exactly one bit period
//  2. Loopback      : TX -> RX, fixed corner bytes + random bytes, back to back
//  3. Baud error    : RX receives frames sent 2% fast and 2% slow
//  4. Glitch        : a low pulse shorter than half a bit is not a start bit
//  5. Frame error   : a 0 stop bit sets frame_error and is not accepted
//--------------------------------------------------------------------
module tb_uart;

localparam int  CLK_FREQ = 50_000_000;
localparam int  BAUD     = 115_200;
localparam int  CLK_NS   = 20;
localparam int  TX_DIV   = CLK_FREQ / BAUD;          // clocks per TX bit
localparam real BIT_NS   = TX_DIV * CLK_NS;          // 8680 ns

logic       clk = 0, reset;
logic       tx_start;
logic [7:0] tx_data;
logic       tx, tx_busy, tx_done;
logic       rx;
logic [7:0] rx_data;
logic       rx_done, rx_busy, rx_frame_error;

logic       use_tb_line = 0;     // 0: loopback (rx = tx), 1: testbench drives rx
logic       tb_line     = 1;
assign rx = use_tb_line ? tb_line : tx;

uart_top #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut (.*);

always #(CLK_NS/2) clk = ~clk;

int errors = 0, checks = 0;

// every byte the receiver reports
logic [7:0] rx_log[$];
always @(posedge clk) if (rx_done) rx_log.push_back(rx_data);

task automatic check(bit ok, string msg);
    checks++;
    if (ok) $display("PASS: %s", msg);
    else begin errors++; $display("FAIL: %s", msg); end
endtask

task automatic send(input logic [7:0] b);
    @(negedge clk);
    tx_data  = b;
    tx_start = 1;
    @(negedge clk);
    tx_start = 0;
    @(posedge tx_done);
endtask

// drive one frame on rx from the testbench with a chosen bit time
task automatic drive_frame(input logic [7:0] b, input real bit_ns, input bit stop_bit = 1);
    tb_line = 0;                       #(bit_ns);
    for (int i = 0; i < 8; i++) begin tb_line = b[i]; #(bit_ns); end
    tb_line = stop_bit;                #(bit_ns);
    tb_line = 1;                       #(bit_ns);
endtask

initial begin
    reset = 1; tx_start = 0; tx_data = 0;
    repeat (5) @(negedge clk);
    reset = 0;
    repeat (5) @(negedge clk);

    //---------------------------------------------------------- 1
    $display("\n===== 1. TX bit timing (0x55, %0d clocks per bit) =====", TX_DIV);
    begin
        automatic realtime t_edge[$];
        fork
            send(8'h55);
            begin
                @(negedge tx); t_edge.push_back($realtime);          // start bit begins
                repeat (9) begin @(tx); t_edge.push_back($realtime); end
                @(negedge tx_busy); t_edge.push_back($realtime);     // end of stop bit
            end
        join
        for (int i = 0; i < 10; i++) begin
            automatic realtime w = t_edge[i+1] - t_edge[i];
            check((w > BIT_NS - 1.5*CLK_NS) && (w < BIT_NS + 1.5*CLK_NS),
                  $sformatf("bit %0d width = %0.0f ns (expected %0.0f)", i, w, BIT_NS));
        end
    end

    //---------------------------------------------------------- 2
    $display("\n===== 2. Loopback TX -> RX =====");
    begin
        automatic logic [7:0] sent[$];
        automatic logic [7:0] corner[] = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h0F, 8'hF0, 8'h01, 8'h80};
        repeat (2 * 16 * 27) @(posedge clk);                         // let RX finish test 1's frame
        rx_log.delete();
        foreach (corner[i]) begin send(corner[i]); sent.push_back(corner[i]); end
        repeat (24) begin
            automatic logic [7:0] r = $urandom;
            send(r); sent.push_back(r);
        end
        repeat (TX_DIV) @(posedge clk);                              // last stop bit sampled
        check(rx_log.size() == sent.size(),
              $sformatf("received %0d of %0d bytes", rx_log.size(), sent.size()));
        begin
            automatic int bad = 0;
            foreach (sent[i]) if (i >= rx_log.size() || rx_log[i] !== sent[i]) bad++;
            check(bad == 0, $sformatf("all %0d bytes match in order (%0d mismatches)", sent.size(), bad));
        end
        check(rx_frame_error == 0, "no frame error during loopback");
    end

    //---------------------------------------------------------- 3
    $display("\n===== 3. RX with baud-rate error =====");
    use_tb_line = 1;
    for (int k = 0; k < 2; k++) begin
        automatic real scale = (k == 0) ? 0.98 : 1.02;
        rx_log.delete();
        drive_frame(8'hA5, BIT_NS * scale);
        drive_frame(8'h3C, BIT_NS * scale);
        check(rx_log.size() == 2 && rx_log[0] == 8'hA5 && rx_log[1] == 8'h3C,
              $sformatf("bit time x%0.2f: received %0d bytes %p", scale, rx_log.size(), rx_log));
    end

    //---------------------------------------------------------- 4
    $display("\n===== 4. Glitch rejection =====");
    rx_log.delete();
    tb_line = 0; #(BIT_NS / 4); tb_line = 1;                         // quarter-bit low pulse
    #(2 * BIT_NS);
    check(rx_log.size() == 0 && !rx_busy, "quarter-bit glitch ignored, receiver back in IDLE");
    drive_frame(8'h96, BIT_NS);
    check(rx_log.size() == 1 && rx_log[0] == 8'h96, "next real frame still received");

    //---------------------------------------------------------- 5
    $display("\n===== 5. Frame error =====");
    rx_log.delete();
    drive_frame(8'h42, BIT_NS, 0);                                   // stop bit = 0
    check(rx_frame_error && rx_log.size() == 0, "bad stop bit: frame_error set, byte rejected");
    #(2 * BIT_NS);                                                   // line idle high again
    drive_frame(8'h24, BIT_NS);
    check(!rx_frame_error && rx_log.size() == 1 && rx_log[0] == 8'h24, "next good frame clears frame_error");

    if (errors == 0) $display("\n*** UART: ALL %0d CHECKS PASSED ***", checks);
    else             $display("\n*** UART: %0d OF %0d CHECKS FAILED ***", errors, checks);
    $finish;
end

initial begin
    #50ms;
    $display("TIMEOUT");
    $finish;
end

endmodule
