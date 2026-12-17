`timescale 1ns / 1ps
//--------------------------------------------------------------------
// UART transmitter - 8 data bits, no parity, 1 stop bit (8N1), LSB first
//
// tx_enable is a 1-clock tick once per bit period (from baud_rate_generator).
// A start request is held in WAIT until the next tick, so the start bit,
// every data bit and the stop bit each last exactly one bit period.
//
// start : pulse in IDLE; data is captured at that moment
// done  : 1-clock pulse at the end of the stop bit
// busy  : high from the start request until the end of the stop bit
//--------------------------------------------------------------------
module uart_transmitter(
    input  logic       clk,
    input  logic       reset,
    input  logic       start,
    input  logic       tx_enable,
    input  logic [7:0] data,
    output logic       out,
    output logic       done,
    output logic       busy
);

typedef enum logic [2:0] {IDLE, WAIT, START, DATA, STOP} state_t;
state_t     ps;
logic [2:0] counter;
logic [7:0] shift_register;

always_ff @(posedge clk)
begin
    if (reset)
    begin
        ps             <= IDLE;
        counter        <= '0;
        shift_register <= '0;
        done           <= 1'b0;
    end
    else
    begin
        done <= 1'b0;
        case (ps)
            IDLE:  if (start)
                   begin
                       shift_register <= data;     // capture the byte immediately
                       ps             <= WAIT;
                   end
            WAIT:  if (tx_enable) ps <= START;     // align the start bit to a baud tick
            START: if (tx_enable)
                   begin
                       ps      <= DATA;
                       counter <= '0;
                   end
            DATA:  if (tx_enable)
                   begin
                       shift_register <= shift_register >> 1;
                       if (counter == 3'd7)
                           ps <= STOP;
                       else
                           counter <= counter + 3'd1;
                   end
            STOP:  if (tx_enable)
                   begin
                       ps   <= IDLE;
                       done <= 1'b1;
                   end
            default: ps <= IDLE;
        endcase
    end
end

assign busy = (ps != IDLE);

always_comb
begin
    case (ps)
        START:   out = 1'b0;
        DATA:    out = shift_register[0];
        default: out = 1'b1;              // IDLE, WAIT, STOP: line idles high
    endcase
end

endmodule
