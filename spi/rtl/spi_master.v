`timescale 1ns/1ps
//--------------------------------------------------------------------
// SPI master - mode 0 (CPOL = 0, CPHA = 0), MSB first, 8-bit transfers
//
//  * MOSI holds bit 7 before the first SCLK edge.
//  * MISO is sampled on every rising SCLK edge.
//  * The next MOSI bit is shifted out on every falling SCLK edge.
//  * SCLK = clk / (2 * CLK_DIV).
//
// start   : 1-cycle pulse (or level) in IDLE begins a transfer of tx_data
// done    : 1-cycle pulse when the transfer has finished; rx_data is valid
// busy/SS : busy high and SS low for the whole transfer
//--------------------------------------------------------------------
module spi_master #(
    parameter CLK_DIV = 8          // system clocks per SCLK half-period (>= 2)
)(
    input            clk,
    input            start,
    input            reset,
    input      [7:0] tx_data,
    input            miso,
    output reg       mosi,
    output reg       busy,
    output reg       done,
    output reg [7:0] rx_data,
    output reg       sclk,
    output reg       SS
);

localparam IDLE     = 2'b00;
localparam DATA     = 2'b01;
localparam COMPLETE = 2'b10;

reg [1:0] ps, ns;
reg [$clog2(CLK_DIV)-1:0] div_cnt;
reg [2:0] bit_cnt;
reg [7:0] tx_reg;
reg [7:0] rx_reg;

wire half_tick     = (div_cnt == CLK_DIV - 1);          // SCLK toggles on this cycle
wire last_bit_fall = half_tick && sclk && (bit_cnt == 3'd7);

// state register
always @(posedge clk)
begin
    if (reset)
        ps <= IDLE;
    else
        ps <= ns;
end

// next-state and output logic
always @(*)
begin
    ns   = ps;
    busy = 1'b1;
    done = 1'b0;
    SS   = 1'b0;
    case (ps)
        IDLE: begin
            busy = 1'b0;
            SS   = 1'b1;
            if (start)
                ns = DATA;
        end
        DATA: begin
            if (last_bit_fall)
                ns = COMPLETE;
        end
        COMPLETE: begin
            busy = 1'b0;
            done = 1'b1;
            SS   = 1'b1;
            ns   = IDLE;
        end
        default: ns = IDLE;
    endcase
end

// datapath
always @(posedge clk)
begin
    if (reset)
    begin
        sclk    <= 1'b0;
        div_cnt <= 0;
        bit_cnt <= 3'd0;
        tx_reg  <= 8'd0;
        rx_reg  <= 8'd0;
        rx_data <= 8'd0;
        mosi    <= 1'b0;
    end
    else
    begin
        case (ps)
            IDLE: begin
                sclk    <= 1'b0;
                div_cnt <= 0;
                bit_cnt <= 3'd0;
                if (start)
                begin
                    tx_reg <= tx_data;
                    mosi   <= tx_data[7];      // bit 7 is valid before the first edge
                end
            end

            DATA: begin
                if (half_tick)
                begin
                    div_cnt <= 0;
                    sclk    <= ~sclk;
                    if (!sclk)
                    begin
                        // rising edge: sample MISO
                        rx_reg <= {rx_reg[6:0], miso};
                    end
                    else if (bit_cnt == 3'd7)
                    begin
                        // last falling edge: all 8 bits have been sampled
                        rx_data <= rx_reg;
                    end
                    else
                    begin
                        // falling edge: present the next bit on MOSI
                        bit_cnt <= bit_cnt + 3'd1;
                        tx_reg  <= {tx_reg[6:0], 1'b0};
                        mosi    <= tx_reg[6];
                    end
                end
                else
                    div_cnt <= div_cnt + 1'b1;
            end

            default: ;  // COMPLETE: hold
        endcase
    end
end

endmodule
