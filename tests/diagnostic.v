module Top(input sys_clk,input sys_rst,output [5:0] led,input uart_rx,output uart_tx,input btn1);
    wire clk,locked;
    Clock27 clock_source(.clkin(sys_clk),.clkout(clk),.locked(locked));
    reg [23:0] ticks=0;
    always @(posedge clk) ticks<=ticks+1;
    assign led={sys_rst,btn1,ticks[23:20]};
    reg [7:0] baud_count=0;
    reg serial_bit=1;
    assign uart_tx=serial_bit;
    always @(posedge clk) begin
        if(baud_count>=233) begin baud_count<=0;serial_bit<=~serial_bit;end
        else baud_count<=baud_count+1'b1;
    end
endmodule
