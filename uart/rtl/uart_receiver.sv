`timescale 1ns / 1ps
//--------------------------------------------------------------------
// UART receiver - 8N1, LSB first, 16x oversampling
//
// rx_enable is a 1-clock tick 16 times per bit (from baud_rate_generator).
//  * The serial input passes through a 2-flop synchronizer.
//  * A falling edge starts a frame; the start bit is re-checked at its
//    middle (8 ticks later), so glitches shorter than half a bit are ignored.
//  * Each data bit and the stop bit are sampled at their middle (every 16 ticks).
//
// done        : 1-clock pulse when a byte with a valid stop bit is received
// data        : last good byte
// frame_error : set when the stop bit is 0; cleared by the next good byte
// busy        : high while a frame is being received
//--------------------------------------------------------------------
module uart_receiver(
    input  logic       clk,
    input  logic       reset,
    input  logic       rx_enable,
    input  logic       in,
    output logic       busy,
    output logic       done,
    output logic       frame_error,
    output logic [7:0] data
);

typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;
state_t     ps;
logic [3:0] prescale_counter;
logic [2:0] counter;
logic [7:0] shift_register;
logic       in_meta, in_sync;

// synchronize the asynchronous serial input
always_ff @(posedge clk)
begin
    if (reset)
        {in_meta, in_sync} <= 2'b11;
    else
        {in_meta, in_sync} <= {in, in_meta};
end

assign busy = (ps != IDLE);

always_ff @(posedge clk)
begin
    if (reset)
    begin
        ps               <= IDLE;
        prescale_counter <= '0;
        counter          <= '0;
        shift_register   <= '0;
        data             <= '0;
        done             <= 1'b0;
        frame_error      <= 1'b0;
    end
    else
    begin
        done <= 1'b0;
        if (rx_enable)
        begin
            case (ps)
                IDLE: if (!in_sync)
                      begin
                          ps               <= START;
                          prescale_counter <= '0;
                      end

                START: if (prescale_counter == 4'd7)        // middle of the start bit
                       begin
                           prescale_counter <= '0;
                           counter          <= '0;
                           ps               <= in_sync ? IDLE : DATA;   // glitch -> back to IDLE
                       end
                       else
                           prescale_counter <= prescale_counter + 4'd1;

                DATA: if (prescale_counter == 4'd15)        // middle of a data bit
                      begin
                          prescale_counter <= '0;
                          shift_register   <= {in_sync, shift_register[7:1]};
                          if (counter == 3'd7)
                              ps <= STOP;
                          else
                              counter <= counter + 3'd1;
                      end
                      else
                          prescale_counter <= prescale_counter + 4'd1;

                STOP: if (prescale_counter == 4'd15)        // middle of the stop bit
                      begin
                          prescale_counter <= '0;
                          ps               <= IDLE;
                          if (in_sync)
                          begin
                              data        <= shift_register;
                              done        <= 1'b1;
                              frame_error <= 1'b0;
                          end
                          else
                              frame_error <= 1'b1;
                      end
                      else
                          prescale_counter <= prescale_counter + 4'd1;

                default: ps <= IDLE;
            endcase
        end
    end
end

endmodule
