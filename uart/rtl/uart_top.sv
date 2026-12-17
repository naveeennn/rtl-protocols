`timescale 1ns / 1ps
//--------------------------------------------------------------------
// UART top: baud-rate generator + transmitter + receiver (8N1)
//--------------------------------------------------------------------
module uart_top #(
    parameter int CLK_FREQ = 50_000_000,
    parameter int BAUD     = 9600
)(
    input  logic       clk,
    input  logic       reset,
    // transmit side
    input  logic       tx_start,
    input  logic [7:0] tx_data,
    output logic       tx,
    output logic       tx_busy,
    output logic       tx_done,
    // receive side
    input  logic       rx,
    output logic [7:0] rx_data,
    output logic       rx_done,
    output logic       rx_busy,
    output logic       rx_frame_error
);

logic tx_tick, rx_tick;

baud_rate_generator #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD), .OVERSAMPLE(16)) baud (
    .clk(clk), .tx_reset(reset), .rx_reset(reset),
    .tx_enable(tx_tick), .rx_enable(rx_tick)
);

uart_transmitter transmitter (
    .clk(clk), .reset(reset), .start(tx_start), .tx_enable(tx_tick),
    .data(tx_data), .out(tx), .done(tx_done), .busy(tx_busy)
);

uart_receiver receiver (
    .clk(clk), .reset(reset), .rx_enable(rx_tick), .in(rx),
    .busy(rx_busy), .done(rx_done), .frame_error(rx_frame_error), .data(rx_data)
);

endmodule
