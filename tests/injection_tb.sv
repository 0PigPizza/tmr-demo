`timescale 1ns/1ps
module injection_tb;
  reg clk=0,rst=1;
  wire tx; wire [5:0] led;
  SoC #(.RAM_ADDR_WIDTH(8)) dut(.clk(clk),.rst(rst),.uart_rx(1'b1),.uart_tx(tx),.led(led),.btn(1'b0));
  always #5 clk=~clk;
  reg [31:0] address=0,data=0;
  reg [1:0] we=0; reg [2:0] re=0;
  wire [95:0] addresses={3{address}}, values={3{data}};
  wire [5:0] writes={3{we}};
  wire [8:0] reads={3{re}};
  integer lanes,bitno,i,checks=0;
  reg [31:0] expected[0:2]; reg [31:0] vote;
  task write_reg(input [31:0] offset,input [31:0] value);
    begin
      @(negedge clk); address=768+offset; data=value; we=3; re=0;
      @(negedge clk); we=0;
    end
  endtask
  task read_check(input [31:0] offset,input [31:0] value);
    begin
      @(negedge clk); address=768+offset; re=7; we=0;
      @(posedge clk); #1;
      if(dut.ram_dout!==value) $fatal(1,"MMIO offset %d got %x expected %x",offset,dut.ram_dout,value);
      checks=checks+1;
      @(negedge clk); re=0;
    end
  endtask
  initial begin
    force dut.ram_addr=addresses;
    force dut.ram_din=values;
    force dut.ram_we=writes;
    force dut.ram_re=reads;
    repeat(3) @(negedge clk); rst=0;
    for(lanes=0;lanes<8;lanes=lanes+1) begin
      for(bitno=0;bitno<32;bitno=bitno+1) begin
        write_reg(0,32'h80000000|lanes);
        write_reg(4,32'b1<<bitno);
        write_reg(8,32'h963ca55a);
        for(i=0;i<3;i=i+1) expected[i]=32'h963ca55a ^ ((lanes&(1<<i)) ? (32'b1<<bitno):0);
        vote=(expected[0]&expected[1])|(expected[0]&expected[2])|(expected[1]&expected[2]);
        read_check(12,vote);
        for(i=0;i<3;i=i+1) read_check(16+i*4,expected[i]);
        read_check(28,8|((expected[0]!=vote)?1:0)|((expected[1]!=vote)?2:0)|((expected[2]!=vote)?4:0));
        read_check(32,1);
        // An armed injector must not touch ordinary data-memory writes.
        @(negedge clk); address=256; data=32'hcafe1234; re=0; we=3;
        #1;
        if(dut.ramio.dinA!==data || dut.ramio.weA!==3) $fatal(1,"Injection escaped result MMIO boundary");
        checks=checks+1;
        @(negedge clk); we=0;
        write_reg(0,0); write_reg(8,32'h13579bdf);
        read_check(12,32'h13579bdf);
        read_check(32,2);
      end
    end
    write_reg(0,32'h80000000); read_check(28,0); read_check(32,0);
    $display("INJECTION_SIM_PASS: %0d MMIO assertions, all 8 lane masks x 32 bits, scoped recovery",checks);
    $finish;
  end
endmodule
