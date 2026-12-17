`timescale 1ns/1ps
//--------------------------------------------------------------------
// SPI system test: spi_master connected to spi_slave.
// Every transfer sends one byte in each direction at the same time:
//   master tx_data -> MOSI -> slave rx_data
//   slave  tx_data -> MISO -> master rx_data
// Both directions are checked for fixed corner bytes and random bytes.
//--------------------------------------------------------------------
module tb_spi_system;

reg        clk = 1'b0;
reg        reset;
reg        start;
reg  [7:0] m_tx, s_tx;
wire       mosi, miso, sclk, SS;
wire       m_busy, m_done, s_busy, s_done;
wire [7:0] m_rx, s_rx;

integer errors = 0;
integer checks = 0;
integer k;

spi_master master (
    .clk(clk), .start(start), .reset(reset), .tx_data(m_tx), .miso(miso),
    .mosi(mosi), .busy(m_busy), .done(m_done), .rx_data(m_rx), .sclk(sclk), .SS(SS)
);

spi_slave slave (
    .SS(SS), .sclk(sclk), .reset(reset), .tx_data(s_tx), .mosi(mosi),
    .miso(miso), .busy(s_busy), .done(s_done), .rx_data(s_rx)
);

always #5 clk = ~clk;

task automatic exchange(input [7:0] master_byte, input [7:0] slave_byte);
    begin
        @(negedge clk);
        m_tx  = master_byte;
        s_tx  = slave_byte;
        start = 1'b1;
        wait (m_busy === 1'b1);      // handshake: hold start until the master accepts it
        @(negedge clk);
        start = 1'b0;
        @(posedge m_done);
        #1;
        checks = checks + 1;
        if (m_rx !== slave_byte || s_rx !== master_byte || s_done !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL: master sent %02h, slave got %02h | slave sent %02h, master got %02h | slave done=%b",
                     master_byte, s_rx, slave_byte, m_rx, s_done);
        end else
            $display("PASS: master %02h -> slave %02h | slave %02h -> master %02h",
                     master_byte, s_rx, slave_byte, m_rx);
    end
endtask

initial begin
    reset = 1'b1; start = 1'b0; m_tx = 8'h00; s_tx = 8'h00;
    repeat (4) @(negedge clk);
    reset = 1'b0;

    exchange(8'hA5, 8'h3C);
    exchange(8'h00, 8'hFF);
    exchange(8'hFF, 8'h00);
    exchange(8'h81, 8'h5A);
    exchange(8'h01, 8'h80);

    for (k = 0; k < 20; k = k + 1)
        exchange($random, $random);

    if (errors == 0)
        $display("\n*** SPI SYSTEM: ALL %0d EXCHANGES PASSED ***", checks);
    else
        $display("\n*** SPI SYSTEM: %0d OF %0d EXCHANGES FAILED ***", errors, checks);
    $finish;
end

initial begin
    #200000;
    $display("TIMEOUT: done never asserted");
    $finish;
end

endmodule
