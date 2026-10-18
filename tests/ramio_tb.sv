`timescale 1ns/1ps
module ramio_tb;
    reg clk=0,rst=1;
    always #18.518519 clk=~clk;
    reg [1:0] we=0;
    reg [2:0] re=0;
    reg [9:0] addr=0;
    reg [31:0] data=0;
    wire [31:0] out,ir;
    wire tx;
    wire [5:0] led;
    RAMIO #(.ADDR_WIDTH(8),.CLK_FREQ(27000000),.BAUD_RATE(115200)) dut(
        .clk(clk),.rst(rst),.weA(we),.reA(re),.addrA(addr),.dinA(data),.doutA(out),
        .addrB(10'b0),.doutB(ir),.led(led),.uart_tx(tx),.uart_rx(tx));
    integer checks=0,i;
    reg [7:0] values[0:3];
    task write_mem(input [9:0] a,input [1:0] w,input [31:0] d);
        begin
            @(negedge clk); addr=a;we=w;data=d;re=0;
            @(posedge clk); #1;
            @(negedge clk);we=0;
        end
    endtask
    task check_read(input [9:0] a,input [2:0] r,input [31:0] expected);
        begin
            @(negedge clk);addr=a;re=r;we=0;
            @(posedge clk); #1;
            if(out !== expected) $fatal(1,"RAMIO read addr=%h mode=%b got=%h expected=%h",a,r,out,expected);
            checks=checks+1;
            @(negedge clk);re=0;
        end
    endtask
    initial begin
        repeat(4) @(posedge clk);
        @(negedge clk);rst=0;
        write_mem(0,3,32'h80ff7f01);
        check_read(0,7,32'h80ff7f01);
        check_read(0,1,1);
        check_read(1,1,32'h7f);
        check_read(2,1,32'hff);
        check_read(3,1,32'h80);
        check_read(2,5,32'hffffffff);
        check_read(3,5,32'hffffff80);
        check_read(0,2,32'h7f01);
        check_read(2,2,32'h80ff);
        check_read(2,6,32'hffff80ff);
        write_mem(1,1,32'hab);
        check_read(0,7,32'h80ffab01);
        write_mem(2,2,32'h1234);
        check_read(0,7,32'h1234ab01);
        write_mem(4,3,32'hdeadbeef);
        check_read(4,7,32'hdeadbeef);
        check_read(0,7,32'h1234ab01);
        write_mem(1023,1,32'h2a);
        if(led!==6'h2a) $fatal(1,"LED register write failed");
        values[0]=8'h01;values[1]=8'h55;values[2]=8'h80;values[3]=8'hff;
        for(i=0;i<4;i=i+1) begin
            write_mem(1022,1,values[i]);
            wait(dut.uartrx_dr);
            repeat(4) @(posedge clk);
            check_read(1021,1,{24'b0,values[i]});
            check_read(1021,1,0);
            repeat(600) @(posedge clk);
            check_read(1022,1,0);
        end
        @(negedge clk);rst=1;
        repeat(3) @(posedge clk);#1;
        if(led!==6'h3f || tx!==1'b1) $fatal(1,"Peripheral reset failed");
        $display("RAMIO_SIM_PASS: %0d read checks, byte/half/word stores and sign extension, LED, UART loopback and reset",checks);
        $finish;
    end
    initial begin repeat(50000) @(posedge clk);$fatal(1,"RAMIO timeout");end
endmodule
