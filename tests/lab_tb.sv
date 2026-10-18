`timescale 1ns/1ps
module lab_tb;
  parameter integer BAUD=1000000;
  parameter integer STOP_BITS=1;
  parameter integer JITTER=0;
  parameter COMMAND_FILE="build/lab-commands.hex";
  reg clk=0, rst=0, rx=1;
  wire tx;
  wire [5:0] led;
  Top #(.BAUD_RATE(BAUD)) dut(.sys_clk(clk),.sys_rst(rst),.led(led),.uart_rx(rx),.uart_tx(tx),.btn1(1'b0));
  always #18.518519 clk=~clk;
  localparam real BIT_NS=(13500000/BAUD)*74.074076;
  reg [7:0] commands[0:8191];
  integer index=0,lines=0,bit_i,prior;
  integer ack_count=0,column=0,ack_high=0,ack_value=0;
  reg ack_frame=0;
  reg [7:0] ch;
  function integer digit(input [7:0] c);
    begin
      if(c>="0" && c<="9") digit=c-"0";
      else if(c>="a" && c<="f") digit=c-"a"+10;
      else begin $fatal(1,"Invalid ACK hex"); digit=0; end
    end
  endfunction
  always begin
    @(negedge tx);
    #(BIT_NS*1.5);
    for(bit_i=0;bit_i<8;bit_i=bit_i+1) begin ch[bit_i]=tx; #(BIT_NS); end
    if(tx!==1'b1) $fatal(1,"Bad UART stop bit");
    $write("%c",ch);
    if(column==0) ack_frame=(ch=="@");
    if(ack_frame && column==1) ack_high=digit(ch);
    if(ack_frame && column==2) ack_value=ack_high*16+digit(ch);
    if(ch==10) begin
      if(ack_frame) ack_count=ack_count+1;
      else lines=lines+1;
      column=0;
    end else column=column+1;
  end
  task send(input [7:0] value);
    integer b,previous_ack;
    begin
      previous_ack=ack_count;
      rx=0; #(BIT_NS);
      for(b=0;b<8;b=b+1) begin rx=value[b]; #(BIT_NS); end
      rx=1; #(BIT_NS*STOP_BITS);
      wait(ack_count>previous_ack);
      if(ack_value!=value) $fatal(1,"ACK mismatch sent=%x received=%x",value,ack_value);
      if(JITTER) #(($urandom%100)*37.037038);
    end
  endtask
  initial begin
    $readmemh(COMMAND_FILE,commands);
    wait(lines==1);
    #(BIT_NS*4);
    while(commands[index]!=0) begin
      prior=lines;
      while(commands[index]!=10 && commands[index]!=0) begin send(commands[index]); index=index+1; end
      send(10); index=index+1;
      wait(lines>prior); #(BIT_NS*4);
    end
    $display("LAB_UART_SIM_PASS: %0d response lines",lines);
    $finish;
  end
  initial begin
    repeat(6000000) @(posedge clk);
    $fatal(1,"Firmware UART timeout lines=%0d command byte=%0d",lines,index);
  end
endmodule
