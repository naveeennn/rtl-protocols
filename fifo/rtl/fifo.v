`timescale 1ns / 1ps
module fifo(
 input  clk,
 input  reset,
 input  [7:0] data_in,
 input  wr,
 input  rd,
 output reg [7:0] data_out,
 output reg full,
 output reg empty
);

reg write_valid;
reg read_valid;



reg [2:0] write;  //write pointer
reg [2:0] read;   //read pointer

reg [7:0] storage [0:7];
reg [3:0] counter;


always@(posedge clk)
begin
 
//reset
if(reset)
begin
write   <= 3'b000;
read    <= 3'b000;
counter <= 4'b0000;
end

else
begin


//counter logic
if(read_valid && write_valid)
counter <= counter;
else
begin
if(read_valid)
counter <= counter - 4'b0001;
if(write_valid)
counter <= counter + 4'b0001;
end

//pointer logic
if(read_valid && read == 3'b111)
read <= 3'b000;
else if(read_valid && read != 3'b111)
read <= read + 3'b001;
if(write_valid && write == 3'b111)
write <= 3'b000;
else if(write_valid && write != 3'b111)
write <= write + 3'b001;

//data logic

if(write_valid)
storage[write] <= data_in;
end
end


always@(*)
begin
if(reset)
begin
write_valid = 0;
read_valid  = 0;
empty = 1;
full = 0;
data_out = 8'b00000000;   // assigned on every path: no latch
end

else
begin
read_valid = 0;
write_valid = 0;
data_out = 8'b00000000;
//full logic
if(counter == 4'b1000)
full = 1'b1;
else
full = 1'b0;
//empty logic
if(counter == 4'b000)
empty = 1'b1;
else
empty = 1'b0;

//valid logic
if(wr && rd)
begin
if(!empty)
begin
write_valid = 1'b1;
read_valid  = 1'b1;
end
else
write_valid = 1'b1;
end
else
begin
if(wr && !full)
write_valid = 1'b1;
if(rd && !empty)
read_valid = 1'b1;
end

if(read_valid)
data_out = storage[read];   // blocking assignment in combinational logic

end
end
endmodule
