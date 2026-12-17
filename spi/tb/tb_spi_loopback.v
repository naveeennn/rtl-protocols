`timescale 1ns/1ps
//--------------------------------------------------------------------
// SPI master loopback test: MOSI is wired straight back to MISO.
// In mode 0 the bit the master drives must be the bit it samples back,
// so rx_data must equal tx_data after every transfer. Covers back-to-back
// transfers, a reset in the middle, and random bytes.
//--------------------------------------------------------------------
module tb_spi_loopback;

reg        clk = 1'b0;
reg        reset;
reg        start;
reg  [7:0] tx_data;
wire       mosi, busy, done, sclk, SS;
wire [7:0] rx_data;
wire       miso = mosi;            // loopback

integer errors = 0;
integer checks = 0;
integer k;

spi_master dut (
    .clk(clk), .start(start), .reset(reset), .tx_data(tx_data), .miso(miso),
    .mosi(mosi), .busy(busy), .done(done), .rx_data(rx_data), .sclk(sclk), .SS(SS)
);

always #5 clk = ~clk;              // 100 MHz

task automatic do_transfer(input [7:0] data);
    begin
        @(negedge clk);
        tx_data = data;
        start = 1'b1;
        wait (busy === 1'b1);      // handshake: hold start until the master accepts it
        @(negedge clk);
        start = 1'b0;
        @(posedge done);
        #1;
        checks = checks + 1;
        if (rx_data !== data || SS !== 1'b1 || busy !== 1'b0) begin
            errors = errors + 1;
            $display("FAIL: sent 0x%02h, read back 0x%02h (SS=%b busy=%b)", data, rx_data, SS, busy);
        end else
            $display("PASS: sent 0x%02h, read back 0x%02h", data, rx_data);
    end
endtask

initial begin
    reset = 1'b1; start = 1'b0; tx_data = 8'h00;
    repeat (4) @(negedge clk);
    reset = 1'b0;

    do_transfer(8'h3C);            // first transfer after reset
    do_transfer(8'h5A);            // back-to-back
    do_transfer(8'hF0);
    do_transfer(8'h81);
    do_transfer(8'h00);
    do_transfer(8'hFF);

    reset = 1'b1;                  // reset between transfers
    @(negedge clk);
    reset = 1'b0;
    do_transfer(8'h66);

    for (k = 0; k < 16; k = k + 1)
        do_transfer($random);

    if (errors == 0)
        $display("\n*** SPI LOOPBACK: ALL %0d TRANSFERS PASSED ***", checks);
    else
        $display("\n*** SPI LOOPBACK: %0d OF %0d TRANSFERS FAILED ***", errors, checks);
    $finish;
end

initial begin
    #200000;
    $display("TIMEOUT: done never asserted");
    $finish;
end

endmodule
