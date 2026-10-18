`timescale 1ns/1ps
module uart_rx_tb;
  reg clk=0,rst=1,rx=1,go=1;
  wire [7:0] data; wire dr;
  UartRx #(.CLK_FREQ(160000),.BAUD_RATE(10000)) dut(.clk(clk),.rst(rst),.rx(rx),.go(go),.data(data),.dr(dr));
  always #5 clk=~clk;
  localparam integer BIT_NS=160;
  integer i,b,checks=0;
  reg [7:0] previous=0,value;
  task frame(input [7:0] byte_value,input valid_stop);
    integer n;
    begin
      #(($urandom%9)+1); rx=0; #(BIT_NS);
      for(n=0;n<8;n=n+1) begin
        rx=byte_value[n]; #(BIT_NS);
        if(data!==previous || dr) $fatal(1,"Receiver exposed partial byte");
      end
      rx=valid_stop; #(BIT_NS); rx=1;
    end
  endtask
  initial begin
    repeat(4) @(negedge clk);rst=0;
    // A low pulse shorter than half a bit must not become a byte.
    rx=0; #30; rx=1; #2000;
    if(dr || data!==0) $fatal(1,"False start accepted");checks=checks+1;
    frame(8'h96,0); #2000;
    if(dr || data!==0) $fatal(1,"Bad stop bit accepted");checks=checks+1;
    for(i=0;i<256;i=i+1) begin
      value=i;frame(value,1);
      if(!dr || data!==value) $fatal(1,"Receive mismatch %x %x",value,data);
      previous=value;
      repeat(20) @(negedge clk);
      if(!dr || data!==value) $fatal(1,"Complete byte not held for acknowledgment");
      go=0;repeat(3) @(negedge clk);go=1;
      if(dr || data!==value) $fatal(1,"Acknowledgment changed stored byte");
      checks=checks+3;
    end
    $display("UART_RX_SIM_PASS: %0d assertions; all 256 bytes, phase jitter, false start, bad stop, stable data and acknowledgment",checks);
    $finish;
  end
  initial begin #10000000; $fatal(1,"UART RX timeout"); end
endmodule
