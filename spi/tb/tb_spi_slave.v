`timescale 1ns / 1ps
//------------------------------------------------------------------
// Testbench for spi_slave
// Acts as an SPI "master": sets up MOSI on negedge sclk, samples
// MISO on posedge sclk (SPI mode 0), and checks both the
// transmitted (MISO) and received (rx_data) bytes against what
// was actually driven.
//------------------------------------------------------------------
module tb_spi_slave;

    reg         SS;
    reg         sclk;
    reg         reset;
    reg  [7:0]  tx_data;
    reg         mosi;
    wire        miso;
    wire        busy;
    wire        done;
    wire [7:0]  rx_data;

    integer     i;
    integer     errors;
    reg  [7:0]  slave_tx_byte;   // byte we ask the DUT to transmit on MISO
    reg  [7:0]  master_tx_byte;  // byte the tb drives on MOSI (what DUT should receive)
    reg  [7:0]  captured_miso;   // bits actually seen on MISO

    spi_slave DUT (
        .SS      (SS),
        .sclk    (sclk),
        .reset   (reset),
        .tx_data (tx_data),
        .mosi    (mosi),
        .miso    (miso),
        .busy    (busy),
        .done    (done),
        .rx_data (rx_data)
    );

    // Free running 10MHz sclk
    initial sclk = 1'b0;
    always #50 sclk = ~sclk;

    initial begin
        reset   = 1'b1;
        SS      = 1'b1;
        mosi    = 1'b0;
        tx_data = 8'h00;
        errors  = 0;
        repeat (3) @(posedge sclk);
        reset = 1'b0;
        @(negedge sclk);
    end

    task automatic do_transfer(input [7:0] slave_byte, input [7:0] master_byte);
        begin
            slave_tx_byte  = slave_byte;
            master_tx_byte = master_byte;
            tx_data        = slave_byte;
            captured_miso  = 8'h00;

            // Master presents bit7 and asserts SS ahead of the first edge
            mosi = master_byte[7];
            @(negedge sclk);
            SS = 1'b0;

            // Priming edge: DUT loads tx_register / first MISO bit
            @(posedge sclk);
            captured_miso[7] = miso;

            // Remaining 7 bits
            for (i = 6; i >= 0; i = i - 1) begin
                @(negedge sclk);
                mosi = master_byte[i];
                @(posedge sclk);
                captured_miso[i] = miso;
            end

            // Let the FSM settle in COMPLETE, then end the transaction
            @(negedge sclk);   // keep SS low until after the last sampling edge
            SS = 1'b1;
            @(posedge sclk);

            $display("---------------------------------------------------");
            $display("t=%0t  MISO expected=%h  captured=%h  -> %s",
                      $time, slave_tx_byte, captured_miso,
                      (captured_miso === slave_tx_byte) ? "OK" : "MISMATCH");
            $display("t=%0t  RX   expected=%h  rx_data =%h  -> %s",
                      $time, master_tx_byte, rx_data,
                      (rx_data === master_tx_byte) ? "OK" : "MISMATCH");
            $display("busy=%b done=%b", busy, done);

            if (captured_miso !== slave_tx_byte) errors = errors + 1;
            if (rx_data !== master_tx_byte)      errors = errors + 1;

            repeat (2) @(posedge sclk);
        end
    endtask

    initial begin
        
        

        @(negedge reset);
        @(negedge sclk);

        do_transfer(8'hA5, 8'h3C);
        do_transfer(8'h5A, 8'hF0);
        do_transfer(8'hFF, 8'h00);
        do_transfer(8'h00, 8'hFF);

        $display("=====================================================");
        if (errors == 0)
            $display("*** SPI SLAVE: ALL CHECKS PASSED (%0d transfers) ***", 4);
        else
            $display("*** SPI SLAVE: %0d CHECK(S) FAILED ***", errors);

        #100;
        $finish;
    end

endmodule