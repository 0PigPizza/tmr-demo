`timescale 1ns/1ps
module tmr_tb;
    reg clk=0, rst=0, rx=1, btn=0;
    wire tx;
    wire [5:0] led;
    Top dut(.sys_clk(clk),.sys_rst(rst),.led(led),.uart_rx(rx),.uart_tx(tx),.btn1(btn));
    always #18.518519 clk=~clk;
    localparam real BIT_NS=234*37.037038;
    integer hello_count=0, byte_index=0, fault_lane=-1;
    integer checked_cycles=0;
    reg [7:0] ch;
    localparam [103:0] expected={"Hello world",8'h0d,8'h0a};
    integer bit_i;
    always begin
        @(negedge tx);
        fork : receive_or_reset
        begin
        #(BIT_NS*1.5);
        for(bit_i=0;bit_i<8;bit_i=bit_i+1) begin ch[bit_i]=tx; #(BIT_NS); end
        if (tx !== 1'b1) $fatal(1,"UART stop bit invalid");
        if (ch !== expected[8*(12-byte_index)+:8]) $fatal(1,"UART mismatch index=%0d got=%02x expected=%02x",byte_index,ch,expected[8*(12-byte_index)+:8]);
        byte_index=byte_index+1;
        if(byte_index==13) begin
            byte_index=0;
            hello_count=hello_count+1;
            $display("Hello world [frame %0d, fault lane %0d]",hello_count,fault_lane);
        end
        end
        begin
            @(posedge dut.rst);
            byte_index=0;
        end
        join_any
        disable receive_or_reset;
        if(dut.rst) wait(!dut.rst);
    end
    integer a,b;
    always @(negedge clk) begin
        if (!dut.rst) begin
            a=(fault_lane==0)?1:0;
            b=(fault_lane==2)?1:2;
            if(dut.soc.pc[a*32+:32] !== dut.soc.pc[b*32+:32]) $fatal(1,"Healthy lanes lost PC lockstep");
            if(dut.soc.voted_pc !== dut.soc.pc[a*32+:32]) $fatal(1,"PC vote failed");
            if(dut.soc.ram_we[a*2+:2] !== dut.soc.ram_we[b*2+:2] || dut.soc.voted_ram_we !== dut.soc.ram_we[a*2+:2]) $fatal(1,"Write enable vote failed");
            if(dut.soc.ram_re[a*3+:3] !== dut.soc.ram_re[b*3+:3] || dut.soc.voted_ram_re !== dut.soc.ram_re[a*3+:3]) $fatal(1,"Read enable vote failed");
            if(dut.soc.ram_addr[a*32+:32] !== dut.soc.ram_addr[b*32+:32] || dut.soc.voted_ram_addr !== dut.soc.ram_addr[a*32+:32]) $fatal(1,"Address vote failed");
            if(dut.soc.ram_din[a*32+:32] !== dut.soc.ram_din[b*32+:32] || dut.soc.voted_ram_din !== dut.soc.ram_din[a*32+:32]) $fatal(1,"Data vote failed");
            checked_cycles=checked_cycles+1;
        end
    end
    task restart;
        begin
            // Wait for the current frame's stop bit and CPU handshake.
            repeat(1000) @(posedge clk);
            @(negedge clk); rst=1;
            repeat(10) @(posedge clk);
            @(negedge clk); rst=0;
        end
    endtask
    initial begin
        wait(hello_count==3);
        @(posedge clk); fault_lane=0;
        force dut.soc.cpu_lane[0].cpu.pc=32'hdeadbeec;
        force dut.soc.cpu_lane[0].cpu.ram_we=2'b11;
        force dut.soc.cpu_lane[0].cpu.ram_re=3'b111;
        force dut.soc.cpu_lane[0].cpu.ram_addr=32'h7ffe;
        force dut.soc.cpu_lane[0].cpu.ram_din=32'hbad0bad0;
        wait(hello_count==5);
        rst=1;
        wait(dut.rst);
        release dut.soc.cpu_lane[0].cpu.pc;
        release dut.soc.cpu_lane[0].cpu.ram_we;
        release dut.soc.cpu_lane[0].cpu.ram_re;
        release dut.soc.cpu_lane[0].cpu.ram_addr;
        release dut.soc.cpu_lane[0].cpu.ram_din;
        fault_lane=-1; restart();
        wait(hello_count==6);
        @(posedge clk); fault_lane=1;
        force dut.soc.cpu_lane[1].cpu.pc=32'hdeadbeec;
        force dut.soc.cpu_lane[1].cpu.ram_we=2'b11;
        force dut.soc.cpu_lane[1].cpu.ram_re=3'b111;
        force dut.soc.cpu_lane[1].cpu.ram_addr=32'h7ffe;
        force dut.soc.cpu_lane[1].cpu.ram_din=32'hbad0bad0;
        wait(hello_count==8);
        rst=1;
        wait(dut.rst);
        release dut.soc.cpu_lane[1].cpu.pc;
        release dut.soc.cpu_lane[1].cpu.ram_we;
        release dut.soc.cpu_lane[1].cpu.ram_re;
        release dut.soc.cpu_lane[1].cpu.ram_addr;
        release dut.soc.cpu_lane[1].cpu.ram_din;
        fault_lane=-1; restart();
        wait(hello_count==9);
        @(posedge clk); fault_lane=2;
        force dut.soc.cpu_lane[2].cpu.pc=32'hdeadbeec;
        force dut.soc.cpu_lane[2].cpu.ram_we=2'b11;
        force dut.soc.cpu_lane[2].cpu.ram_re=3'b111;
        force dut.soc.cpu_lane[2].cpu.ram_addr=32'h7ffe;
        force dut.soc.cpu_lane[2].cpu.ram_din=32'hbad0bad0;
        wait(hello_count==11);
        rst=1;
        wait(dut.rst);
        release dut.soc.cpu_lane[2].cpu.pc;
        release dut.soc.cpu_lane[2].cpu.ram_we;
        release dut.soc.cpu_lane[2].cpu.ram_re;
        release dut.soc.cpu_lane[2].cpu.ram_addr;
        release dut.soc.cpu_lane[2].cpu.ram_din;
        fault_lane=-1; restart();
        wait(hello_count==12);
        repeat(1000) @(posedge clk);
        force dut.pll_locked=1'b0;
        repeat(4) @(posedge clk);
        release dut.pll_locked;
        wait(hello_count==13);
        $display("TMR_SIM_PASS: cold boot, 13 exact UART frames, 3 lane fault injections, 3 reset recoveries, PLL unlock recovery, %0d voted cycles",checked_cycles);
        $finish;
    end
    initial begin
        repeat(3000000) @(posedge clk);
        $fatal(1,"Timeout: hello frames=%0d",hello_count);
    end
endmodule
