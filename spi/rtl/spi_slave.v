`timescale 1ns / 1ps
//--------------------------------------------------------------------
// SPI slave - mode 0 (CPOL = 0, CPHA = 0), MSB first, 8-bit transfers
//
//  * tx_data is captured when SS falls; its bit 7 is on MISO at once,
//    before the master's first SCLK edge.
//  * MOSI is sampled on every rising SCLK edge.
//  * The next MISO bit is presented on every falling SCLK edge.
//  * SS high resets the bit counters, so every transfer starts clean.
//
// busy : high while SS is low
// done : goes high on the 8th rising edge with rx_data valid, and stays
//        high until the first SCLK edge of the next transfer
//--------------------------------------------------------------------
module spi_slave(
    input            SS,
    input            sclk,
    input            reset,
    input      [7:0] tx_data,
    input            mosi,
    output           miso,
    output           busy,
    output reg       done,
    output reg [7:0] rx_data
);

wire       clear = reset | SS;   // idle or reset: restart the bit counters
reg  [7:0] tx_latch;
reg  [2:0] tx_cnt;               // bits already shifted out on MISO
reg  [7:0] rx_reg;
reg  [2:0] rx_cnt;               // bits already sampled from MOSI

assign busy = !SS;
assign miso = SS ? 1'b0 : tx_latch[3'd7 - tx_cnt];

// capture the byte to transmit at the start of the transfer
always @(negedge SS or posedge reset)
begin
    if (reset)
        tx_latch <= 8'd0;
    else
        tx_latch <= tx_data;
end

// transmit side: move to the next bit on each falling edge
always @(negedge sclk or posedge clear)
begin
    if (clear)
        tx_cnt <= 3'd0;
    else
        tx_cnt <= tx_cnt + 3'd1;
end

// receive side: sample MOSI on each rising edge
always @(posedge sclk or posedge clear)
begin
    if (clear)
    begin
        rx_cnt <= 3'd0;
        rx_reg <= 8'd0;
    end
    else
    begin
        rx_reg <= {rx_reg[6:0], mosi};
        rx_cnt <= rx_cnt + 3'd1;
    end
end

// completed byte (not cleared by SS, so the result survives the end of the transfer)
always @(posedge sclk or posedge reset)
begin
    if (reset)
    begin
        rx_data <= 8'd0;
        done    <= 1'b0;
    end
    else if (!SS)
    begin
        if (rx_cnt == 3'd7)
        begin
            rx_data <= {rx_reg[6:0], mosi};
            done    <= 1'b1;
        end
        else if (rx_cnt == 3'd0)
            done <= 1'b0;
    end
end

endmodule
