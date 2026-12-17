`timescale 1ns / 1ps
//--------------------------------------------------------------------
// Baud-rate generator
//   tx_enable : 1-clock tick once per bit period        (CLK_FREQ / BAUD)
//   rx_enable : 1-clock tick OVERSAMPLE times per bit    (CLK_FREQ / (BAUD*OVERSAMPLE))
//--------------------------------------------------------------------
module baud_rate_generator #(
    parameter int CLK_FREQ   = 50_000_000,
    parameter int BAUD       = 9600,
    parameter int OVERSAMPLE = 16
)(
    input  logic clk,
    input  logic tx_reset,
    input  logic rx_reset,
    output logic tx_enable,
    output logic rx_enable
);

localparam int CYCLE_TX = CLK_FREQ / BAUD;
// rounded to the nearest integer so the RX bit time stays close to the TX bit time
localparam int CYCLE_RX = (CLK_FREQ + (BAUD * OVERSAMPLE) / 2) / (BAUD * OVERSAMPLE);

logic [$clog2(CYCLE_TX)-1:0] tx_counter;
logic [$clog2(CYCLE_RX)-1:0] rx_counter;

always_ff @(posedge clk)
begin
    if (tx_reset)
    begin
        tx_enable  <= 1'b0;
        tx_counter <= '0;
    end
    else if (tx_counter == CYCLE_TX - 1)
    begin
        tx_counter <= '0;
        tx_enable  <= 1'b1;
    end
    else
    begin
        tx_counter <= tx_counter + 1'b1;
        tx_enable  <= 1'b0;
    end
end

always_ff @(posedge clk)
begin
    if (rx_reset)
    begin
        rx_enable  <= 1'b0;
        rx_counter <= '0;
    end
    else if (rx_counter == CYCLE_RX - 1)
    begin
        rx_counter <= '0;
        rx_enable  <= 1'b1;
    end
    else
    begin
        rx_counter <= rx_counter + 1'b1;
        rx_enable  <= 1'b0;
    end
end

endmodule
